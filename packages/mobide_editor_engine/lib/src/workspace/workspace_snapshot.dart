import 'editor_workspace.dart';
import 'open_document_store.dart';
import 'workspace_file.dart';
import 'workspace_file_system_snapshot_provider.dart';

Map<String, String> _normalizeAndValidateSnapshotContents(
  Map<String, String> contents,
) {
  final normalized = <String, String>{};

  for (final entry in contents.entries) {
    final path = normalizeWorkspacePath(entry.key);

    if (normalized.containsKey(path)) {
      throw ArgumentError.value(
        entry.key,
        'contents',
        'Multiple entries resolve to the same workspace path: $path',
      );
    }

    normalized[path] = entry.value;
  }

  final paths = normalized.keys.toSet();

  for (final path in paths) {
    var separator = path.indexOf('/');

    while (separator != -1) {
      final parent = path.substring(0, separator);

      if (paths.contains(parent)) {
        throw ArgumentError.value(
          path,
          'contents',
          'A file cannot also be a parent directory: $parent',
        );
      }

      separator = path.indexOf('/', separator + 1);
    }
  }

  return normalized;
}

/// An immutable view of workspace file contents captured during one operation.
///
/// Persisted files represent a consistent point in time when the underlying
/// file system implements [WorkspaceFileSystemSnapshotProvider]. The legacy
/// file-system fallback does not guarantee an atomic multi-file capture.
class WorkspaceSnapshot {
  WorkspaceSnapshot._({
    required this.workspaceId,
    required this.rootPath,
    required Map<String, String> contents,
    required this.capturedAt,
  })  : contents = Map<String, String>.unmodifiable(contents),
        files = List<WorkspaceFile>.unmodifiable(
          contents.keys.map((path) => WorkspaceFile(path: path)).toList()
            ..sort((a, b) => a.path.compareTo(b.path)),
        );

  final String workspaceId;
  final String rootPath;
  final List<WorkspaceFile> files;
  final Map<String, String> contents;
  final DateTime capturedAt;

  bool containsFile(String relativePath) {
    return contents.containsKey(normalizeWorkspacePath(relativePath));
  }

  String readFile(String relativePath) {
    final path = normalizeWorkspacePath(relativePath);
    final content = contents[path];

    if (content == null) {
      throw StateError('File not found in workspace snapshot: $path');
    }

    return content;
  }

  /// Captures persisted workspace files and overlays all currently open documents.
  ///
  /// File systems implementing [WorkspaceFileSystemSnapshotProvider] provide
  /// a consistent persisted-file snapshot. Other file systems use a legacy
  /// per-file read fallback without an atomicity guarantee.
  ///
  /// Open document contents take precedence over persisted file contents.
  /// Open documents are retained even if their files no longer exist on disk.
  static Future<WorkspaceSnapshot> capture({
    required EditorWorkspace workspace,
    required OpenDocumentReader openDocuments,
    DateTime? capturedAt,
  }) async {
    final openByPath = openDocuments.documentsByPath;
    final contents = <String, String>{};

    final fileSystem = workspace.fileSystem;

    if (fileSystem is WorkspaceFileSystemSnapshotProvider) {
      final snapshotProvider =
          fileSystem as WorkspaceFileSystemSnapshotProvider;
      contents.addAll(await snapshotProvider.readSnapshot());
    } else {
      final workspaceFiles = await workspace.listFiles();

      for (final file in workspaceFiles) {
        final openDocument = openByPath[file.path];
        contents[file.path] =
            openDocument?.text ?? await workspace.readFile(file.path);
      }
    }

    for (final entry in openByPath.entries) {
      contents[normalizeWorkspacePath(entry.key)] = entry.value.text;
    }

    final validatedContents = _normalizeAndValidateSnapshotContents(contents);

    return WorkspaceSnapshot._(
      workspaceId: workspace.id,
      rootPath: workspace.rootPath,
      contents: validatedContents,
      capturedAt: capturedAt ?? DateTime.now(),
    );
  }
}
