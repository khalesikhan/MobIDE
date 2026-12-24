import 'dart:async';

import '../models/editor_document.dart';
import 'editor_workspace.dart';
import 'open_document_store.dart';
import 'workspace_file.dart';

/// Coordinates open documents and persistence for any editor workspace.
///
/// This class is intentionally independent of project metadata and language
/// analysis so it can serve both standalone and project editing modes.
class WorkspaceDocumentSession {
  WorkspaceDocumentSession({
    required this.workspace,
    OpenDocumentStore? openDocuments,
  }) : openDocuments = openDocuments ?? OpenDocumentStore();

  final EditorWorkspace workspace;
  final OpenDocumentStore openDocuments;

  bool _isClosed = false;
  Future<void> _operationTail = Future<void>.value();
  int _pendingSaveCount = 0;
  final Map<String, int> _pendingSavesByPath = {};

  Future<T> _runExclusive<T>(Future<T> Function() operation) {
    final previous = _operationTail;
    final completer = Completer<void>();
    _operationTail = completer.future;

    return previous.then((_) => operation()).whenComplete(() {
      completer.complete();
    });
  }

  bool get isClosed => _isClosed;

  Future<List<WorkspaceFile>> listFiles() {
    _ensureOpen();
    return workspace.listFiles();
  }

  Future<EditorDocument> openFile(String path) async {
    _ensureOpen();

    final normalizedPath = normalizeWorkspacePath(path);
    final existing = openDocuments.get(normalizedPath);
    if (existing != null) return existing;

    final text = await workspace.readFile(normalizedPath);
    _ensureOpen();

    // Another request may have opened this file while the read was pending.
    final openedWhileReading = openDocuments.get(normalizedPath);
    if (openedWhileReading != null) return openedWhileReading;

    final document = EditorDocument(
      id: '${workspace.id}:$normalizedPath',
      text: text,
    );

    openDocuments.open(
      normalizedPath,
      document,
      savedText: text,
    );

    return document;
  }

  void updateDocument(String path, EditorDocument document) {
    _ensureOpen();
    openDocuments.update(path, document);
  }

  Future<void> saveFile(String path) {
    _ensureOpen();
    final normalizedPath = normalizeWorkspacePath(path);

    _pendingSaveCount += 1;
    _pendingSavesByPath[normalizedPath] =
        (_pendingSavesByPath[normalizedPath] ?? 0) + 1;

    final save = _runExclusive(() async {
      _ensureOpen();

      final document = openDocuments.get(normalizedPath);
      if (document == null) {
        throw StateError('Document is not open: $normalizedPath');
      }

      await workspace.writeFile(normalizedPath, document.text);

      if (_isClosed) return;

      final latest = openDocuments.get(normalizedPath);
      if (latest != null && latest.text == document.text) {
        openDocuments.markSaved(normalizedPath);
      }
    });

    return save.whenComplete(() {
      _pendingSaveCount -= 1;

      final remaining = (_pendingSavesByPath[normalizedPath] ?? 1) - 1;
      if (remaining == 0) {
        _pendingSavesByPath.remove(normalizedPath);
      } else {
        _pendingSavesByPath[normalizedPath] = remaining;
      }
    });
  }

  bool isDirty(String path) {
    _ensureOpen();
    return openDocuments.isDirty(path);
  }

  EditorDocument? closeFile(
    String path, {
    bool discardChanges = false,
  }) {
    _ensureOpen();
    final normalizedPath = normalizeWorkspacePath(path);

    if ((_pendingSavesByPath[normalizedPath] ?? 0) > 0) {
      throw StateError(
        'Cannot close a document while it is being saved: $normalizedPath',
      );
    }

    return openDocuments.close(
      normalizedPath,
      discardChanges: discardChanges,
    );
  }

  void close({bool discardChanges = false}) {
    if (_isClosed) return;
    if (_pendingSaveCount > 0) {
      throw StateError('Cannot close while file saves are pending.');
    }

    // Keep the session usable if dirty documents prevent closing.
    openDocuments.clear(discardChanges: discardChanges);
    _isClosed = true;
  }

  void _ensureOpen() {
    if (_isClosed) {
      throw StateError('Workspace document session is closed.');
    }
  }
}
