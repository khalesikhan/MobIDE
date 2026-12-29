import 'dart:async';

import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import 'editor_session.dart';
import 'editor_file_operations.dart';

class WorkspaceFileCreationRecoveryException implements Exception {
  const WorkspaceFileCreationRecoveryException({
    required this.operationError,
    required this.recoveryError,
  });

  final Object operationError;
  final Object recoveryError;

  @override
  String toString() =>
      'Workspace file creation failed and cleanup also failed: '
      '$operationError; cleanup error: $recoveryError';
}

/// General-purpose editor session for any opened workspace.
class WorkspaceEditorSession
    implements
        EditorSession,
        EditorSessionFileOperations,
        EditorSessionPathChanges {
  WorkspaceEditorSession({
    required this.workspace,
    OpenDocumentStore? openDocuments,
    this.fileOperations,
  }) : documentSession = WorkspaceDocumentSession(
          workspace: workspace,
          openDocuments: openDocuments,
        );

  @override
  final EditorWorkspace workspace;

  final WorkspaceDocumentSession documentSession;

  final EditorFileOperations? fileOperations;

  final StreamController<Map<String, String>> _pathChanges =
      StreamController<Map<String, String>>.broadcast(sync: true);
  Future<void> _fileLifecycleTail = Future<void>.value();
  int _pendingFileLifecycleOperations = 0;

  Future<T> _runFileLifecycleExclusive<T>(
    Future<T> Function() operation,
  ) {
    _pendingFileLifecycleOperations++;

    final previous = _fileLifecycleTail;
    final completer = Completer<void>();
    _fileLifecycleTail = completer.future;

    return previous.then((_) => operation()).whenComplete(() {
      _pendingFileLifecycleOperations--;
      completer.complete();
    });
  }

  @override
  Stream<Map<String, String>> get pathChanges => _pathChanges.stream;

  @override
  OpenDocumentStore get openDocuments => documentSession.openDocuments;

  @override
  Future<List<WorkspaceFile>> listFiles() {
    return documentSession.listFiles();
  }

  @override
  Future<List<EditorFileEntry>> listDirectory([String path = '']) {
    return _runFileLifecycleExclusive(() async {
      _ensureOpen();
      final normalizedPath =
          path.trim().isEmpty ? '' : normalizeWorkspacePath(path);
      final entries =
          await _requireFileOperations().listDirectory(normalizedPath);
      return List<EditorFileEntry>.unmodifiable(entries);
    });
  }

  @override
  Future<EditorFileEntry> createDirectory(
    String parentPath,
    String name,
  ) {
    return _runFileLifecycleExclusive(() async {
      _ensureOpen();
      final normalizedParent =
          parentPath.trim().isEmpty ? '' : normalizeWorkspacePath(parentPath);
      return _requireFileOperations().createDirectory(
        normalizedParent,
        name,
      );
    });
  }

  @override
  Future<EditorFileEntry> createFile(
    String parentPath,
    String name, {
    String content = '',
  }) {
    return _runFileLifecycleExclusive(() async {
      _ensureOpen();
      final normalizedParent =
          parentPath.trim().isEmpty ? '' : normalizeWorkspacePath(parentPath);
      return _requireFileOperations().createFile(
        normalizedParent,
        name,
        content: content,
      );
    });
  }

  /// Creates a file from a scratch document and adopts that same document
  /// into the workspace without replacing its editor identity or revision.
  Future<EditorFileEntry> createFileFromDocument(
    String parentPath,
    String name,
    EditorDocument document,
  ) {
    return _runFileLifecycleExclusive(() async {
      _ensureOpen();
      final normalizedParent = parentPath.trim().isEmpty
          ? ''
          : normalizeWorkspacePath(parentPath);
      final operations = _requireFileOperations();
      final created = await operations.createFile(
        normalizedParent,
        name,
        content: document.text,
      );

      String? existingDocumentPath;
      for (final entry in openDocuments.documentsByPath.entries) {
        if (identical(entry.value, document)) {
          existingDocumentPath = entry.key;
          break;
        }
      }

      try {
        _ensureOpen();
        final normalizedCreatedPath = normalizeWorkspacePath(created.path);
        if (existingDocumentPath != null) {
          // Save As keeps the previous file on disk while adopting the
          // existing open document at the newly created path.
          openDocuments.movePath(
            existingDocumentPath,
            normalizedCreatedPath,
          );
        } else {
          openDocuments.open(
            normalizedCreatedPath,
            document,
            savedText: document.text,
          );
        }
      } catch (operationError) {
        try {
          await operations.delete(normalizeWorkspacePath(created.path));
        } catch (recoveryError) {
          throw WorkspaceFileCreationRecoveryException(
            operationError: operationError,
            recoveryError: recoveryError,
          );
        }
        rethrow;
      }

      return created;
    });
  }

  @override
  Future<EditorFileEntry> copy(
    String sourcePath,
    String destinationDirectoryPath,
  ) {
    return _runFileLifecycleExclusive(() async {
      _ensureOpen();
      final source = normalizeWorkspacePath(sourcePath);
      final destination = destinationDirectoryPath.trim().isEmpty
          ? ''
          : normalizeWorkspacePath(destinationDirectoryPath);
      return _requireFileOperations().copy(source, destination);
    });
  }

  @override
  Future<EditorDocument> openFile(String path) {
    return _runFileLifecycleExclusive(
      () => documentSession.openFile(path),
    );
  }

  @override
  void updateDocument(String path, EditorDocument document) {
    documentSession.updateDocument(path, document);
  }

  @override
  Future<void> saveFile(String path) {
    return _runFileLifecycleExclusive(
      () => documentSession.saveFile(path),
    );
  }

  @override
  bool isDirty(String path) {
    return documentSession.isDirty(path);
  }

  /// Deletes a workspace entry only when none of its documents are open.
  ///
  /// Opening documents and deletion are serialized to prevent a document
  /// from being opened while its backing file or directory is being deleted.
  @override
  Future<void> delete(String path) {
    return _runFileLifecycleExclusive(() async {
      _ensureOpen();
      final normalizedPath = normalizeWorkspacePath(path);

      final hasOpenDocuments = openDocuments.documentsByPath.keys.any(
        (openPath) =>
            openPath == normalizedPath ||
            openPath.startsWith('$normalizedPath/'),
      );

      if (hasOpenDocuments) {
        throw StateError(
          'Cannot delete an entry while documents inside it are open: '
          '$normalizedPath',
        );
      }

      await _requireFileOperations().delete(normalizedPath);
    });
  }

  /// Deletes an entry and returns its exact backing URI when supported.
  ///
  /// The deletion remains serialized with all other workspace file lifecycle
  /// operations. Non-URI-aware file systems still delete normally and return
  /// null, so callers must not infer an identity from the relative path.
  Future<String?> deleteAndGetUri(String path) {
    return _runFileLifecycleExclusive(() async {
      _ensureOpen();
      final normalizedPath = normalizeWorkspacePath(path);

      final hasOpenDocuments = openDocuments.documentsByPath.keys.any(
        (openPath) =>
            openPath == normalizedPath ||
            openPath.startsWith('$normalizedPath/'),
      );

      if (hasOpenDocuments) {
        throw StateError(
          'Cannot delete an entry while documents inside it are open: '
          '$normalizedPath',
        );
      }

      final operations = _requireFileOperations();
      if (operations is EditorFileDeletionWithUri) {
        return (operations as EditorFileDeletionWithUri)
            .deleteAndGetUri(normalizedPath);
      }

      await operations.delete(normalizedPath);
      return null;
    });
  }

  @override
  Future<EditorFileEntry> rename(String path, String newName) {
    return _runFileLifecycleExclusive(() async {
      _ensureOpen();
      final normalizedPath = normalizeWorkspacePath(path);
      final operations = _requireFileOperations();

      Map<String, String>? validatedMappings;
      final renamed = await operations.rename(
        normalizedPath,
        newName,
        validatePathMappings: (mappings) {
          _validateOpenPathMappings(mappings);
          validatedMappings = Map.unmodifiable(mappings);
        },
      );

      _applyPathMappings(
        validatedMappings ??
            {normalizedPath: renamed.path},
      );

      return renamed;
    });
  }

  @override
  Future<EditorFileEntry> move(
    String sourcePath,
    String destinationDirectoryPath,
  ) {
    return _runFileLifecycleExclusive(() async {
      _ensureOpen();
      final normalizedSource = normalizeWorkspacePath(sourcePath);
      final normalizedDestination = destinationDirectoryPath.trim().isEmpty
          ? ''
          : normalizeWorkspacePath(destinationDirectoryPath);
      final operations = _requireFileOperations();

      Map<String, String>? validatedMappings;
      final moved = await operations.move(
        normalizedSource,
        normalizedDestination,
        validatePathMappings: (mappings) {
          _validateOpenPathMappings(mappings);
          validatedMappings = Map.unmodifiable(mappings);
        },
      );

      _applyPathMappings(
        validatedMappings ??
            {normalizedSource: moved.path},
      );

      return moved;
    });
  }

  @override
  Future<EditorFileMoveResult> moveMany(
    Iterable<String> sourcePaths,
    String destinationDirectoryPath,
  ) {
    return _runFileLifecycleExclusive(() async {
      _ensureOpen();
      final normalizedSources =
          sourcePaths.map(normalizeWorkspacePath).toList(growable: false);
      final normalizedDestination = destinationDirectoryPath.trim().isEmpty
          ? ''
          : normalizeWorkspacePath(destinationDirectoryPath);
      final operations = _requireFileOperations();

      final result = await operations.moveMany(
        normalizedSources,
        normalizedDestination,
        validatePathMappings: _validateOpenPathMappings,
      );

      // Apply successful mappings even if a later item failed.
      _applyPathMappings(result.pathMappings);
      return result;
    });
  }

  EditorFileOperations _requireFileOperations() {
    final operations = fileOperations;
    if (operations == null) {
      throw StateError('Workspace file operations are unavailable.');
    }
    return operations;
  }

  void _ensureOpen() {
    if (documentSession.isClosed) {
      throw StateError('Workspace editor session is closed.');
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
    if (documentSession.isClosed) return;

    final openMappings = _openDocumentMappings(pathMappings);
    if (openMappings.isNotEmpty) {
      openDocuments.validateMovePaths(openMappings);
    }
  }

  void _applyPathMappings(
    Map<String, String> pathMappings,
  ) {
    if (documentSession.isClosed) return;

    final changedMappings = Map<String, String>.fromEntries(
      pathMappings.entries.where(
        (entry) => entry.key != entry.value,
      ),
    );
    if (changedMappings.isEmpty) return;

    final openMappings = _openDocumentMappings(changedMappings);
    if (openMappings.isNotEmpty) {
      openDocuments.movePaths(openMappings);
    }

    // Publish all filesystem changes, including closed files and directories.
    _pathChanges.add(Map.unmodifiable(changedMappings));
  }

  @override
  EditorDocument? closeFile(
    String path, {
    bool discardChanges = false,
  }) {
    return documentSession.closeFile(
      path,
      discardChanges: discardChanges,
    );
  }

  @override
  void close({bool discardChanges = false}) {
    if (documentSession.isClosed) return;

    if (_pendingFileLifecycleOperations > 0) {
      throw StateError(
        'Cannot close the workspace editor session while file operations are pending.',
      );
    }

    documentSession.close(discardChanges: discardChanges);
    unawaited(_pathChanges.close());
  }
}
