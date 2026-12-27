import 'dart:async';

import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import '../data/saf_project_repository.dart';
import '../data/saf_workspace_gateway.dart';
import 'saf_file_manager_service.dart';
import '../../editor/application/editor_session.dart';

class SafProjectSession implements EditorSession, EditorSessionPathChanges {
  SafProjectSession({
    required this.project,
    required this.workspace,
    this.fileManager,
  }) : documentSession = WorkspaceDocumentSession(workspace: workspace);

  final SafProjectRecord project;
  @override
  final EditorWorkspace workspace;
  final SafFileManagerService? fileManager;
  final WorkspaceDocumentSession documentSession;

  @override
  OpenDocumentStore get openDocuments => documentSession.openDocuments;

  final StreamController<Map<String, String>> _pathChanges =
      StreamController<Map<String, String>>.broadcast(sync: true);

  @override
  Stream<Map<String, String>> get pathChanges => _pathChanges.stream;

  @override
  Future<List<WorkspaceFile>> listFiles() async {
    return documentSession.listFiles();
  }

  @override
  Future<EditorDocument> openFile(String path) {
    return documentSession.openFile(path);
  }

  @override
  void updateDocument(String path, EditorDocument document) {
    documentSession.updateDocument(path, document);
  }

  @override
  Future<void> saveFile(String path) async {
    await documentSession.saveFile(path);
  }

  @override
  bool isDirty(String path) => documentSession.isDirty(path);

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

    _applyPathMappings(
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

    _applyPathMappings(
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
    _applyPathMappings(result.pathMappings);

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
    if (documentSession.isClosed) {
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
  void close({
    bool discardChanges = false,
  }) {
    if (documentSession.isClosed) return;

    documentSession.close(discardChanges: discardChanges);
    unawaited(_pathChanges.close());
  }

}
