/// A filesystem entry exposed to the editor without SAF-specific details.
class EditorFileEntry {
  const EditorFileEntry({
    required this.path,
    required this.name,
    required this.isDirectory,
    this.length = 0,
    this.lastModified = 0,
    this.mimeType,
  });

  final String path;
  final String name;
  final bool isDirectory;
  final int length;
  final int lastModified;
  final String? mimeType;
}

/// Optional filesystem capabilities available to an editor session.
abstract interface class EditorFileOperations {
  Future<List<EditorFileEntry>> listDirectory([String path = '']);

  Future<EditorFileEntry> createDirectory(
    String parentPath,
    String name,
  );

  Future<EditorFileEntry> createFile(
    String parentPath,
    String name, {
    String content = '',
  });

  Future<EditorFileEntry> rename(
    String path,
    String newName, {
    void Function(Map<String, String> pathMappings)? validatePathMappings,
  });

  Future<EditorFileEntry> copy(
    String sourcePath,
    String destinationDirectoryPath,
  );

  Future<EditorFileEntry> move(
    String sourcePath,
    String destinationDirectoryPath, {
    void Function(Map<String, String> pathMappings)? validatePathMappings,
  });

  Future<EditorFileMoveResult> moveMany(
    Iterable<String> sourcePaths,
    String destinationDirectoryPath, {
    void Function(Map<String, String> pathMappings)? validatePathMappings,
  });

  Future<void> delete(String path);
}

/// Optional capability for deleting an entry while retrieving its exact
/// backing URI. Implementations must return the URI of the entry they deleted.
abstract interface class EditorFileDeletionWithUri {
  Future<String> deleteAndGetUri(String path);
}

/// Optional capability exposed by sessions that support filesystem actions.
abstract interface class EditorSessionFileOperations {
  Future<List<EditorFileEntry>> listDirectory([String path = '']);

  Future<EditorFileEntry> createDirectory(
    String parentPath,
    String name,
  );

  Future<EditorFileEntry> createFile(
    String parentPath,
    String name, {
    String content = '',
  });

  Future<EditorFileEntry> rename(String path, String newName);

  Future<EditorFileEntry> copy(
    String sourcePath,
    String destinationDirectoryPath,
  );

  Future<EditorFileEntry> move(
    String sourcePath,
    String destinationDirectoryPath,
  );

  Future<EditorFileMoveResult> moveMany(
    Iterable<String> sourcePaths,
    String destinationDirectoryPath,
  );

  Future<void> delete(String path);
}

/// Reports partial success because a batch move may stop after an error.
class EditorFileMoveResult {
  const EditorFileMoveResult({
    required this.movedEntries,
    required this.pathMappings,
    this.error,
  });

  final List<EditorFileEntry> movedEntries;
  final Map<String, String> pathMappings;
  final Object? error;

  bool get isComplete => error == null;
}
