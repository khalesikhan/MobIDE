import 'package:mobide_editor_engine/mobide_editor_engine.dart';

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

/// Optional capability for copying an entry with a caller-selected name.
abstract interface class EditorFileCopyWithName {
  Future<EditorFileEntry> copyAs(
    String sourcePath,
    String destinationDirectoryPath,
    String destinationName,
  );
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

/// Indicates whether the session has an attached filesystem adapter.
/// Optional display name for the workspace root in the Explorer.
abstract interface class EditorSessionDisplayName {
  String get workspaceDisplayName;
}

abstract interface class EditorSessionFileOperationsAvailability {
  bool get hasFileOperations;
}

/// Optional capability for saving a scratch document into a workspace.
abstract interface class EditorSessionSaveAs {
  Future<EditorFileEntry> createFileFromDocument(
    String parentPath,
    String name,
    EditorDocument document,
  );
}

/// Optional capability for deleting an entry and retrieving its backing URI.
abstract interface class EditorSessionFileDeletionWithUri {
  Future<String?> deleteAndGetUri(String path);
}

/// Optional batch filesystem capabilities exposed by workspace sessions.
abstract interface class EditorSessionBatchFileOperations {
  Future<EditorFileBatchResult> copyMany(
    Iterable<String> sourcePaths,
    String destinationDirectoryPath,
  );

  Future<EditorFileBatchResult> renameMany(
    Iterable<String> sourcePaths,
    String baseName,
  );

  Future<EditorFileBatchResult> deleteMany(
    Iterable<String> sourcePaths,
  );
}

/// Reports successful entries and per-path failures from a batch operation.
class EditorFileBatchResult {
  const EditorFileBatchResult({
    this.completedEntries = const [],
    this.pathMappings = const {},
    this.deletedUris = const {},
    this.errors = const {},
  });

  final List<EditorFileEntry> completedEntries;
  final Map<String, String> pathMappings;
  final Map<String, String> deletedUris;
  final Map<String, Object> errors;

  bool get isComplete => errors.isEmpty;
}

/// Reports partial success because a batch move may stop after an error.
class EditorFileMoveResult {
  const EditorFileMoveResult({
    required this.movedEntries,
    required this.pathMappings,
    this.error,
    this.errors = const {},
  });

  final List<EditorFileEntry> movedEntries;
  final Map<String, String> pathMappings;
  final Object? error;
  final Map<String, Object> errors;

  bool get isComplete => error == null && errors.isEmpty;
}
