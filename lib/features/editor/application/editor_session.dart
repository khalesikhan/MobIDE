import 'dart:async';

import 'package:mobide_editor_engine/mobide_editor_engine.dart';

/// Shared document-session contract for standalone and project editing.
abstract interface class EditorSession {
  EditorWorkspace get workspace;

  OpenDocumentStore get openDocuments;

  Future<List<WorkspaceFile>> listFiles();

  Future<EditorDocument> openFile(String path);

  void updateDocument(String path, EditorDocument document);

  Future<void> saveFile(String path);

  bool isDirty(String path);

  EditorDocument? closeFile(
    String path, {
    bool discardChanges = false,
  });

  void close({bool discardChanges = false});
}

/// Optional project-specific path updates.
abstract interface class EditorSessionPathChanges {
  Stream<Map<String, String>> get pathChanges;
}
