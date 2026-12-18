import 'dart:async';

import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import '../data/saf_project_repository.dart';
import '../data/saf_workspace_gateway.dart';
import 'saf_file_manager_service.dart';

class SafProjectSession {
  SafProjectSession({
    required this.project,
    required this.workspace,
    this.fileManager,
  });

  final SafProjectRecord project;
  final EditorWorkspace workspace;
  final SafFileManagerService? fileManager;
  final OpenDocumentStore openDocuments = OpenDocumentStore();

  bool _isClosed = false;

  final StreamController<Map<String, String>> _pathChanges =
      StreamController<Map<String, String>>.broadcast(sync: true);

  Stream<Map<String, String>> get pathChanges => _pathChanges.stream;

  Future<List<WorkspaceFile>> listFiles() async {
    _ensureOpen();
    return workspace.listFiles();
  }

  Future<EditorDocument> openFile(String path) async {
    _ensureOpen();
    final normalizedPath = WorkspaceFile(path: path).path;
    final existing = openDocuments.get(normalizedPath);
    if (existing != null) return existing;

    final text = await workspace.readFile(normalizedPath);
    _ensureOpen();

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

  Future<void> saveFile(String path) async {
    _ensureOpen();
    final document = openDocuments.get(path);
    if (document == null) {
      throw StateError('Document is not open: $path');
    }

    await workspace.writeFile(path, document.text);
    if (_isClosed) return;

    final latest = openDocuments.get(path);
    if (latest != null && latest.text == document.text) {
      openDocuments.markSaved(path);
    }
  }

  bool isDirty(String path) => openDocuments.isDirty(path);

  Future<SafWorkspaceEntry> rename(
    String path,
    String newName,
  ) async {
    _ensureOpen();
    final manager = _requireFileManager();

    Map<String, String>? validatedMappings;
    final renamed = await manager.rename(
      path,
      newName,
      validatePathMappings: (mappings) {
        _validateOpenPathMappings(mappings);
        validatedMappings = Map.unmodifiable(mappings);
      },
    );

    _applyOpenPathMappings(
      validatedMappings ??
          {
            WorkspaceFile(path: path).path: renamed.relativePath,
          },
    );

    return renamed;
  }

  Future<SafWorkspaceEntry> move(
    String sourcePath,
    String destinationDirectoryPath,
  ) async {
    _ensureOpen();
    final manager = _requireFileManager();

    Map<String, String>? validatedMappings;
    final moved = await manager.move(
      sourcePath,
      destinationDirectoryPath,
      validatePathMappings: (mappings) {
        _validateOpenPathMappings(mappings);
        validatedMappings = Map.unmodifiable(mappings);
      },
    );

    _applyOpenPathMappings(
      validatedMappings ??
          {
            WorkspaceFile(path: sourcePath).path: moved.relativePath,
          },
    );

    return moved;
  }

  Future<SafFileManagerMoveResult> moveMany(
    Iterable<String> sourcePaths,
    String destinationDirectoryPath,
  ) async {
    _ensureOpen();
    final manager = _requireFileManager();

    final result = await manager.moveMany(
      sourcePaths,
      destinationDirectoryPath,
      validatePathMappings: _validateOpenPathMappings,
    );

    // Apply successful mappings even when a later batch item fails.
    _applyOpenPathMappings(result.pathMappings);

    return result;
  }

  SafFileManagerService _requireFileManager() {
    final manager = fileManager;
    if (manager == null) {
      throw StateError(
        'File manager is not available for this project.',
      );
    }
    return manager;
  }

  void _ensureOpen() {
    if (_isClosed) {
      throw StateError('Project session is closed.');
    }
  }

  Map<String, String> _openDocumentMappings(
    Map<String, String> pathMappings,
  ) {
    return Map.unmodifiable(
      Map<String, String>.fromEntries(
        pathMappings.entries.where(
          (entry) => openDocuments.isOpen(entry.key),
        ),
      ),
    );
  }

  void _validateOpenPathMappings(
    Map<String, String> pathMappings,
  ) {
    if (_isClosed) return;

    final openMappings = _openDocumentMappings(pathMappings);
    if (openMappings.isNotEmpty) {
      openDocuments.validateMovePaths(openMappings);
    }
  }

  void _applyOpenPathMappings(
    Map<String, String> pathMappings,
  ) {
    if (_isClosed) return;

    final openMappings = _openDocumentMappings(pathMappings);
    if (openMappings.isEmpty) return;

    final changedMappings = Map<String, String>.fromEntries(
      openMappings.entries.where(
        (entry) => entry.key != entry.value,
      ),
    );

    if (changedMappings.isEmpty) return;

    openDocuments.movePaths(changedMappings);
    _pathChanges.add(Map.unmodifiable(changedMappings));
  }

  EditorDocument? closeFile(
    String path, {
    bool discardChanges = false,
  }) {
    _ensureOpen();
    return openDocuments.close(
      path,
      discardChanges: discardChanges,
    );
  }

  void close({
    bool discardChanges = false,
  }) {
    if (_isClosed) return;

    // If clearing fails because of unsaved changes, keep the session open.
    openDocuments.clear(discardChanges: discardChanges);
    _isClosed = true;
    unawaited(_pathChanges.close());
  }
}
