import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import 'editor_session.dart';

/// General-purpose editor session for any opened workspace.
class WorkspaceEditorSession implements EditorSession {
  WorkspaceEditorSession({
    required this.workspace,
    OpenDocumentStore? openDocuments,
  }) : documentSession = WorkspaceDocumentSession(
          workspace: workspace,
          openDocuments: openDocuments,
        );

  @override
  final EditorWorkspace workspace;

  final WorkspaceDocumentSession documentSession;

  @override
  OpenDocumentStore get openDocuments => documentSession.openDocuments;

  @override
  Future<List<WorkspaceFile>> listFiles() {
    return documentSession.listFiles();
  }

  @override
  Future<EditorDocument> openFile(String path) {
    return documentSession.openFile(path);
  }

  @override
  void updateDocument(String path, EditorDocument document) {
    documentSession.updateDocument(path, document);
  }

  @override
  Future<void> saveFile(String path) {
    return documentSession.saveFile(path);
  }

  @override
  bool isDirty(String path) {
    return documentSession.isDirty(path);
  }

  @override
  EditorDocument? closeFile(
    String path, {
    bool discardChanges = false,
  }) {
    return documentSession.closeFile(
      path,
      discardChanges: discardChanges,
    );
  }

  @override
  void close({bool discardChanges = false}) {
    documentSession.close(discardChanges: discardChanges);
  }
}
