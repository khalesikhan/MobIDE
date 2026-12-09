String normalizeWorkspacePath(String path) {
  if (path.trim().isEmpty) {
    throw ArgumentError.value(path, 'path', 'Path cannot be empty.');
  }

  final normalized = path.replaceAll('\\', '/');

  if (normalized.startsWith('/') ||
      RegExp(r'^[a-zA-Z]:').hasMatch(normalized)) {
    throw ArgumentError.value(
      path,
      'path',
      'Workspace paths must be relative.',
    );
  }

  final segments = normalized.split('/');

  if (segments.any(
    (segment) => segment.isEmpty || segment == '.' || segment == '..',
  )) {
    throw ArgumentError.value(
      path,
      'path',
      'Path contains an invalid segment.',
    );
  }

  return segments.join('/');
}

class WorkspaceFile {
  WorkspaceFile({required String path})
      : path = normalizeWorkspacePath(path);

  final String path;

  String get name => path.split('/').last;

  String get extension {
    final fileName = name;
    final index = fileName.lastIndexOf('.');

    if (index <= 0 || index == fileName.length - 1) {
      return '';
    }

    return fileName.substring(index + 1);
  }

  @override
  bool operator ==(Object other) =>
      other is WorkspaceFile && other.path == path;

  @override
  int get hashCode => path.hashCode;
}
