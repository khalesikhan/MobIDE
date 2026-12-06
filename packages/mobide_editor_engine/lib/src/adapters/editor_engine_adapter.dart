import '../controllers/editor_controller.dart';

abstract interface class EditorEngineAdapter {
  String get adapterName;

  Future<void> attach(EditorController controller);

  Future<void> detach();
}
