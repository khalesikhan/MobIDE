import 'workspace_file.dart';

abstract interface class WorkspaceProvider {
  Future<List<WorkspaceFile>> listFiles();

  Future<String> readFile(String relativePath);
}
