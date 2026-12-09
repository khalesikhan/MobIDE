import 'workspace_file.dart';
import 'workspace_file_system.dart';

class EditorWorkspace {
  EditorWorkspace({
    required this.id,
    required this.rootPath,
    required this.fileSystem,
  }) {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(
        id,
        'id',
        'Workspace ID cannot be empty.',
      );
    }

    if (rootPath.trim().isEmpty) {
      throw ArgumentError.value(
        rootPath,
        'rootPath',
        'Workspace root path cannot be empty.',
      );
    }
  }

  final String id;
  final String rootPath;
  final WorkspaceFileSystem fileSystem;

  Future<List<WorkspaceFile>> listFiles() async {
    final files = await fileSystem.listFiles();
    final paths = <String>{};

    for (final file in files) {
      if (!paths.add(file.path)) {
        throw StateError('Duplicate workspace file: ${file.path}');
      }
    }

    final sortedFiles = List<WorkspaceFile>.of(files)
      ..sort((a, b) => a.path.compareTo(b.path));

    return List<WorkspaceFile>.unmodifiable(sortedFiles);
  }

  Future<bool> exists(String relativePath) {
    return fileSystem.exists(normalizeWorkspacePath(relativePath));
  }

  Future<String> readFile(String relativePath) {
    return fileSystem.readFile(normalizeWorkspacePath(relativePath));
  }

  Future<void> writeFile(String relativePath, String content) {
    return fileSystem.writeFile(
      normalizeWorkspacePath(relativePath),
      content,
    );
  }

  Future<bool> deleteFile(String relativePath) {
    return fileSystem.deleteFile(normalizeWorkspacePath(relativePath));
  }
}
