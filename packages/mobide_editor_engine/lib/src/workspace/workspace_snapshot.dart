import 'editor_workspace.dart';
import 'open_document_store.dart';
import 'workspace_file.dart';

/// An immutable view of workspace file contents captured at one point in time.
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
  /// Open document contents take precedence over persisted file contents.
  /// Open documents are retained even if their files no longer exist on disk.
  static Future<WorkspaceSnapshot> capture({
    required EditorWorkspace workspace,
    required OpenDocumentStore openDocuments,
    DateTime? capturedAt,
  }) async {
    final openByPath = openDocuments.documentsByPath;
    final contents = <String, String>{};

    final workspaceFiles = await workspace.listFiles();

    for (final file in workspaceFiles) {
      final openDocument = openByPath[file.path];

      contents[file.path] = openDocument?.text ??
          await workspace.readFile(file.path);
    }

    for (final entry in openByPath.entries) {
      contents[normalizeWorkspacePath(entry.key)] = entry.value.text;
    }

    return WorkspaceSnapshot._(
      workspaceId: workspace.id,
      rootPath: workspace.rootPath,
      contents: contents,
      capturedAt: capturedAt ?? DateTime.now(),
    );
  }
}
