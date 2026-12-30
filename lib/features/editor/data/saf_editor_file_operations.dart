import '../application/editor_file_operations.dart';
import '../../projects/application/saf_file_manager_service.dart';
import '../../projects/data/saf_workspace_gateway.dart';

/// Adapts the SAF file manager to the editor's filesystem contract.
class SafEditorFileOperations
    implements
        EditorFileOperations,
        EditorFileDeletionWithUri,
        EditorFileCopyWithName {
  const SafEditorFileOperations(this._fileManager);

  final SafFileManagerService _fileManager;

  EditorFileEntry _convert(SafWorkspaceEntry entry) {
    return EditorFileEntry(
      path: entry.relativePath,
      name: entry.name,
      isDirectory: entry.isDirectory,
      length: entry.length,
      lastModified: entry.lastModified,
      mimeType: entry.mimeType,
    );
  }

  @override
  Future<List<EditorFileEntry>> listDirectory([String path = '']) async {
    final entries = await _fileManager.listDirectory(path);
    return List<EditorFileEntry>.unmodifiable(entries.map(_convert));
  }

  @override
  Future<EditorFileEntry> createDirectory(
    String parentPath,
    String name,
  ) async {
    return _convert(await _fileManager.createDirectory(parentPath, name));
  }

  @override
  Future<EditorFileEntry> createFile(
    String parentPath,
    String name, {
    String content = '',
  }) async {
    return _convert(
      await _fileManager.createFile(parentPath, name, content: content),
    );
  }

  @override
  Future<EditorFileEntry> rename(
    String path,
    String newName, {
    void Function(Map<String, String> pathMappings)? validatePathMappings,
  }) async {
    return _convert(
      await _fileManager.rename(
        path,
        newName,
        validatePathMappings: validatePathMappings,
      ),
    );
  }

  @override
  Future<EditorFileEntry> copy(
    String sourcePath,
    String destinationDirectoryPath,
  ) async {
    return _convert(
      await _fileManager.copy(sourcePath, destinationDirectoryPath),
    );
  }

  @override
  Future<EditorFileEntry> copyAs(
    String sourcePath,
    String destinationDirectoryPath,
    String destinationName,
  ) async {
    return _convert(
      await _fileManager.copyAs(
        sourcePath,
        destinationDirectoryPath,
        destinationName,
      ),
    );
  }

  @override
  Future<EditorFileEntry> move(
    String sourcePath,
    String destinationDirectoryPath, {
    void Function(Map<String, String> pathMappings)? validatePathMappings,
  }) async {
    return _convert(
      await _fileManager.move(
        sourcePath,
        destinationDirectoryPath,
        validatePathMappings: validatePathMappings,
      ),
    );
  }

  @override
  Future<EditorFileMoveResult> moveMany(
    Iterable<String> sourcePaths,
    String destinationDirectoryPath, {
    void Function(Map<String, String> pathMappings)? validatePathMappings,
  }) async {
    final result = await _fileManager.moveMany(
      sourcePaths,
      destinationDirectoryPath,
      validatePathMappings: validatePathMappings,
    );

    return EditorFileMoveResult(
      movedEntries: List<EditorFileEntry>.unmodifiable(
        result.movedEntries.map(_convert),
      ),
      pathMappings: Map<String, String>.unmodifiable(result.pathMappings),
      error: result.error,
      errors: Map<String, Object>.unmodifiable(result.errors),
    );
  }

  @override
  Future<void> delete(String path) {
    return _fileManager.delete(path);
  }

  @override
  Future<String> deleteAndGetUri(String path) {
    return _fileManager.deleteAndGetUri(path);
  }
}
