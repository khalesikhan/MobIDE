import 'workspace_file.dart';
import 'workspace_provider.dart';

class EditorWorkspace {
  EditorWorkspace({
    required this.id,
    required this.rootPath,
    required this.provider,
  }) {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'Workspace ID cannot be empty.');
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
  final WorkspaceProvider provider;

  Future<List<WorkspaceFile>> listFiles() async {
    final files = await provider.listFiles();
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

  Future<String> readFile(String relativePath) {
    final normalizedPath = normalizeWorkspacePath(relativePath);
    return provider.readFile(normalizedPath);
  }
}
