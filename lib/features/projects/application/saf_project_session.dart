import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import '../data/saf_project_repository.dart';

class SafProjectSession {
  SafProjectSession({
    required this.project,
    required this.workspace,
  });

  final SafProjectRecord project;
  final EditorWorkspace workspace;
  final OpenDocumentStore openDocuments = OpenDocumentStore();

  Future<List<WorkspaceFile>> listFiles() => workspace.listFiles();

  Future<EditorDocument> openFile(String path) async {
    final normalizedPath = WorkspaceFile(path: path).path;
    final existing = openDocuments.get(normalizedPath);
    if (existing != null) return existing;

    final text = await workspace.readFile(normalizedPath);
    final document = EditorDocument(
      id: '${workspace.id}:$normalizedPath',
      text: text,
    );

    openDocuments.open(
      normalizedPath,
      document,
      savedText: text,
    );
    return document;
  }

  void updateDocument(String path, EditorDocument document) {
    openDocuments.update(path, document);
  }

  Future<void> saveFile(String path) async {
    final document = openDocuments.get(path);
    if (document == null) {
      throw StateError('Document is not open: $path');
    }

    await workspace.writeFile(path, document.text);

    final latest = openDocuments.get(path);
    if (latest != null && latest.text == document.text) {
      openDocuments.markSaved(path);
    }
  }

  bool isDirty(String path) => openDocuments.isDirty(path);

  EditorDocument? closeFile(
    String path, {
    bool discardChanges = false,
  }) {
    return openDocuments.close(
      path,
      discardChanges: discardChanges,
    );
  }

  void close({
    bool discardChanges = false,
  }) {
    openDocuments.clear(discardChanges: discardChanges);
  }
}
