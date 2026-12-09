import 'workspace_file.dart';

abstract interface class WorkspaceFileSystem {
  Future<List<WorkspaceFile>> listFiles();

  Future<bool> exists(String relativePath);

  Future<String> readFile(String relativePath);

  Future<void> writeFile(String relativePath, String content);

  Future<bool> deleteFile(String relativePath);
}
