import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import 'saf_workspace_gateway.dart';

class SafWorkspaceFileSystem implements WorkspaceFileSystem {
  SafWorkspaceFileSystem({
    required String rootUri,
    required SafWorkspaceGateway gateway,
  })  : rootUri = _validateRootUri(rootUri),
        _gateway = gateway; // ignore: prefer_initializing_formals

  final String rootUri;
  final SafWorkspaceGateway _gateway;

  static String _validateRootUri(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'content' || value.trim().isEmpty) {
      throw ArgumentError.value(
        value,
        'rootUri',
        'A valid Android content URI is required.',
      );
    }
    return value;
  }

  @override
  Future<List<WorkspaceFile>> listFiles() async {
    final files = <WorkspaceFile>[];

    await for (final entry in _gateway.walk(rootUri)) {
      if (!entry.isDirectory) {
        files.add(WorkspaceFile(path: entry.relativePath));
      }
    }

    files.sort((a, b) => a.path.compareTo(b.path));
    return List<WorkspaceFile>.unmodifiable(files);
  }

  @override
  Future<bool> exists(String relativePath) async {
    final path = normalizeWorkspacePath(relativePath);
    final entry = await _resolve(path);
    return entry != null && !entry.isDirectory;
  }

  @override
  Future<String> readFile(String relativePath) async {
    final path = normalizeWorkspacePath(relativePath);
    final entry = await _resolve(path);

    if (entry == null || entry.isDirectory) {
      throw StateError('Workspace file not found: $path');
    }

    return _gateway.readText(entry.uri);
  }

  @override
  Future<void> writeFile(String relativePath, String content) async {
    final path = normalizeWorkspacePath(relativePath);
    final segments = path.split('/');
    final fileName = segments.removeLast();
    final directoryUri = await _gateway.ensureDirectory(rootUri, segments);

    await _gateway.writeText(directoryUri, fileName, content);
  }

  @override
  Future<bool> deleteFile(String relativePath) async {
    final path = normalizeWorkspacePath(relativePath);
    final entry = await _resolve(path);

    if (entry == null) return false;
    if (entry.isDirectory) {
      throw StateError('The requested workspace path is a directory: $path');
    }

    await _gateway.delete(entry.uri);
    return true;
  }

  Future<SafWorkspaceEntry?> _resolve(String path) {
    return _gateway.child(rootUri, path.split('/'));
  }
}
