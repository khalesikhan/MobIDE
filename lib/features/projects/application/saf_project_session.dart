import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import '../data/saf_project_repository.dart';
import '../../editor/application/editor_session.dart';
import '../../editor/application/editor_file_operations.dart';
import '../../editor/application/workspace_editor_session.dart';
import '../../editor/data/saf_editor_file_operations.dart';
import 'saf_file_manager_service.dart';

/// Project wrapper using the shared workspace document and file lifecycle.
class SafProjectSession
    implements
        EditorSession,
        EditorSessionPathChanges,
        EditorSessionFileOperations,
        EditorSessionBatchFileOperations,
        EditorSessionSaveAs,
        EditorSessionFileDeletionWithUri,
        EditorSessionFileOperationsAvailability,
        EditorSessionDisplayName {
  SafProjectSession({
    required this.project,
    required this.workspace,
    this.fileManager,
  }) : _delegate = WorkspaceEditorSession(
          workspace: workspace,
          fileOperations: fileManager == null
              ? null
              : SafEditorFileOperations(fileManager),
        );

  final SafProjectRecord project;

  @override
  String get workspaceDisplayName => project.displayName;

  @override
  final EditorWorkspace workspace;

  final SafFileManagerService? fileManager;
  final WorkspaceEditorSession _delegate;

  WorkspaceDocumentSession get documentSession => _delegate.documentSession;

  @override
  bool get hasFileOperations => _delegate.hasFileOperations;

  @override
  OpenDocumentStore get openDocuments => _delegate.openDocuments;

  @override
  Stream<Map<String, String>> get pathChanges => _delegate.pathChanges;

  @override
  Future<List<WorkspaceFile>> listFiles() => _delegate.listFiles();

  @override
  Future<EditorDocument> openFile(String path) => _delegate.openFile(path);

  @override
  void updateDocument(String path, EditorDocument document) {
    _delegate.updateDocument(path, document);
  }

  @override
  Future<void> saveFile(String path) => _delegate.saveFile(path);

  @override
  bool isDirty(String path) => _delegate.isDirty(path);

  @override
  EditorDocument? closeFile(
    String path, {
    bool discardChanges = false,
  }) {
    return _delegate.closeFile(path, discardChanges: discardChanges);
  }

  @override
  Future<List<EditorFileEntry>> listDirectory([String path = '']) {
    return _delegate.listDirectory(path);
  }

  @override
  Future<EditorFileEntry> createDirectory(String parentPath, String name) {
    return _delegate.createDirectory(parentPath, name);
  }

  @override
  Future<EditorFileEntry> createFile(
    String parentPath,
    String name, {
    String content = '',
  }) {
    return _delegate.createFile(parentPath, name, content: content);
  }

  @override
  Future<EditorFileEntry> createFileFromDocument(
    String parentPath,
    String name,
    EditorDocument document,
  ) {
    return _delegate.createFileFromDocument(parentPath, name, document);
  }

  @override
  Future<EditorFileEntry> rename(String path, String newName) {
    return _delegate.rename(path, newName);
  }

  @override
  Future<EditorFileEntry> copy(
    String sourcePath,
    String destinationDirectoryPath,
  ) {
    return _delegate.copy(sourcePath, destinationDirectoryPath);
  }

  @override
  Future<EditorFileEntry> move(
    String sourcePath,
    String destinationDirectoryPath,
  ) {
    return _delegate.move(sourcePath, destinationDirectoryPath);
  }

  @override
  Future<EditorFileMoveResult> moveMany(
    Iterable<String> sourcePaths,
    String destinationDirectoryPath,
  ) {
    return _delegate.moveMany(sourcePaths, destinationDirectoryPath);
  }

  @override
  Future<void> delete(String path) => _delegate.delete(path);

  @override
  Future<String?> deleteAndGetUri(String path) {
    return _delegate.deleteAndGetUri(path);
  }

  @override
  Future<EditorFileBatchResult> copyMany(
    Iterable<String> sourcePaths,
    String destinationDirectoryPath,
  ) {
    return _delegate.copyMany(sourcePaths, destinationDirectoryPath);
  }

  @override
  Future<EditorFileBatchResult> renameMany(
    Iterable<String> sourcePaths,
    String baseName,
  ) {
    return _delegate.renameMany(sourcePaths, baseName);
  }

  @override
  Future<EditorFileBatchResult> deleteMany(Iterable<String> sourcePaths) {
    return _delegate.deleteMany(sourcePaths);
  }

  @override
  void close({bool discardChanges = false}) {
    _delegate.close(discardChanges: discardChanges);
  }
}
