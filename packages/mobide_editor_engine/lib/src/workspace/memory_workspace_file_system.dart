import 'workspace_file.dart';
import 'workspace_file_system.dart';
import 'workspace_file_system_snapshot_provider.dart';

class MemoryWorkspaceFileSystem
    implements WorkspaceFileSystem, WorkspaceFileSystemSnapshotProvider {
  MemoryWorkspaceFileSystem({
    Map<String, String> initialFiles = const {},
  }) {
    for (final entry in initialFiles.entries) {
      final path = normalizeWorkspacePath(entry.key);

      if (_files.containsKey(path)) {
        throw StateError('Duplicate workspace file: $path');
      }

      _files[path] = entry.value;
    }
  }

  final Map<String, String> _files = {};

  @override
  Future<Map<String, String>> readSnapshot() async {
    return Map<String, String>.unmodifiable(Map<String, String>.of(_files));
  }

  @override
  Future<List<WorkspaceFile>> listFiles() async {
    final files = _files.keys
        .map((path) => WorkspaceFile(path: path))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    return List<WorkspaceFile>.unmodifiable(files);
  }

  @override
  Future<bool> exists(String relativePath) async {
    final path = normalizeWorkspacePath(relativePath);
    return _files.containsKey(path);
  }

  @override
  Future<String> readFile(String relativePath) async {
    final path = normalizeWorkspacePath(relativePath);
    final content = _files[path];

    if (content == null) {
      throw StateError('File not found: $path');
    }

    return content;
  }

  @override
  Future<void> writeFile(String relativePath, String content) async {
    final path = normalizeWorkspacePath(relativePath);
    _files[path] = content;
  }

  @override
  Future<bool> deleteFile(String relativePath) async {
    final path = normalizeWorkspacePath(relativePath);

    if (!_files.containsKey(path)) {
      return false;
    }

    _files.remove(path);
    return true;
  }
}
