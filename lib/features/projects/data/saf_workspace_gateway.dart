import 'dart:convert';
import 'dart:typed_data';

import 'package:saf/saf.dart';

import 'saf_tree_access.dart';

class SafWorkspaceEntry {
  const SafWorkspaceEntry({
    required this.uri,
    required this.name,
    required this.isDirectory,
    required this.relativePath,
  });

  final String uri;
  final String name;
  final bool isDirectory;
  final String relativePath;
}

abstract interface class SafWorkspaceGateway {
  Future<SafWorkspaceEntry?> pickDirectory();

  Future<bool> hasPersistedAccess(String uri);

  Stream<SafWorkspaceEntry> walk(String rootUri);

  Future<SafWorkspaceEntry?> child(
    String rootUri,
    List<String> pathSegments,
  );

  Future<String> ensureDirectory(
    String rootUri,
    List<String> pathSegments,
  );

  Future<String> readText(String fileUri);

  Future<void> writeText(
    String directoryUri,
    String fileName,
    String content,
  );

  Future<SafWorkspaceEntry> createText(
    String directoryUri,
    String fileName,
    String content,
  );

  Future<void> delete(String uri);
}


class PluginSafWorkspaceGateway implements SafWorkspaceGateway {
  PluginSafWorkspaceGateway({Saf? saf}) : _saf = saf ?? Saf();

  final Saf _saf;

  @override
  Future<SafWorkspaceEntry?> pickDirectory() async {
    final directory = await _saf.pickDirectory(
      persistablePermission: true,
      writePermission: true,
    );
    if (directory == null) return null;

    return SafWorkspaceEntry(
      uri: directory.uri,
      name: directory.name,
      isDirectory: true,
      relativePath: '',
    );
  }

  @override
  Future<bool> hasPersistedAccess(String uri) async {
    final permissions = await _saf.persistedPermissions();
    return permissions.any(
      (permission) =>
          hasPersistedSafTreeAccess(
            grantUri: permission.uri,
            selectedUri: uri,
            canRead: permission.read,
            canWrite: permission.write,
          ),
    );
  }

  @override
  Stream<SafWorkspaceEntry> walk(String rootUri) async* {
    await for (final entry in _saf.walk(rootUri)) {
      yield SafWorkspaceEntry(
        uri: entry.file.uri,
        name: entry.file.name,
        isDirectory: entry.file.isDir,
        relativePath: entry.relativePath,
      );
    }
  }

  @override
  Future<SafWorkspaceEntry?> child(
    String rootUri,
    List<String> pathSegments,
  ) async {
    final file = await _saf.child(rootUri, pathSegments);
    if (file == null) return null;

    return SafWorkspaceEntry(
      uri: file.uri,
      name: file.name,
      isDirectory: file.isDir,
      relativePath: pathSegments.join('/'),
    );
  }

  @override
  Future<String> ensureDirectory(
    String rootUri,
    List<String> pathSegments,
  ) async {
    if (pathSegments.isEmpty) return rootUri;

    final directory = await _saf.mkdirp(rootUri, pathSegments);
    return directory.uri;
  }

  @override
  Future<String> readText(String fileUri) async {
    final bytes = await _saf.readFileBytes(fileUri);
    return utf8.decode(bytes);
  }

  @override
  Future<void> writeText(
    String directoryUri,
    String fileName,
    String content,
  ) async {
    final bytes = Uint8List.fromList(utf8.encode(content));
    await _saf.writeFileBytes(
      directoryUri,
      fileName,
      'text/plain',
      bytes,
      overwrite: true,
    );
  }

  @override
  Future<SafWorkspaceEntry> createText(
    String directoryUri,
    String fileName,
    String content,
  ) async {
    final existing = await _saf.child(directoryUri, [fileName]);
    if (existing != null) {
      throw StateError('File already exists: $fileName');
    }

    final bytes = Uint8List.fromList(utf8.encode(content));
    final created = await _saf.writeFileBytes(
      directoryUri,
      fileName,
      'application/octet-stream',
      bytes,
      overwrite: false,
    );

    if (created.name != fileName) {
      await _saf.delete(created.uri);
      throw StateError(
        'The storage provider changed the requested file name.',
      );
    }

    return SafWorkspaceEntry(
      uri: created.uri,
      name: created.name,
      isDirectory: false,
      relativePath: fileName,
    );
  }

  @override
  Future<void> delete(String uri) => _saf.delete(uri);
}
