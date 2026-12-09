import 'package:mobide_editor_engine/mobide_editor_engine.dart';

abstract interface class EditorEngineAdapter {
  String get adapterName;

  Future<void> attach(EditorController controller);

  /// Updates diagnostics displayed by the attached editor.
  void updateDiagnostics(List<EditorDiagnostic> diagnostics);

  Future<void> detach();
}
