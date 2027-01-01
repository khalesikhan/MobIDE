import 'dart:convert';
import 'dart:typed_data';

import 'package:mobide_saf_native/mobide_saf_native.dart';
import 'package:saf/saf.dart';

import 'saf_tree_access.dart';

class SafWorkspaceEntry {
  const SafWorkspaceEntry({
    required this.uri,
    required this.name,
    required this.isDirectory,
    required this.relativePath,
    this.length = 0,
    this.lastModified = 0,
    this.mimeType,
  });

  final String uri;
  final String name;
  final bool isDirectory;
  final String relativePath;
  final int length;
  final int lastModified;
  final String? mimeType;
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

abstract interface class SafFileManagerGateway {
  Future<List<SafWorkspaceEntry>> listChildren(String directoryUri);

  Future<SafWorkspaceEntry?> stat(String uri);

  Future<SafWorkspaceEntry> createDirectory(
    String parentUri,
    String name,
  );
  Future<SafWorkspaceEntry> createFile(
    String parentUri,
    String name,
    String content,
  );

  Future<SafWorkspaceEntry> createFileBytes(
    String parentUri,
    String name,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  });

  Future<SafWorkspaceEntry> rename(
    String uri,
    String newName,
  );

  Future<void> delete(String uri);

  Future<SafWorkspaceEntry> copy(
    String uri,
    String destinationDirectoryUri,
  );

  Future<SafWorkspaceEntry> move(
    String uri,
    String destinationDirectoryUri,
  );
}

abstract interface class SafWorkspaceCopyWithNameGateway {
  Future<SafWorkspaceEntry> copyAs(
    String uri,
    String destinationDirectoryUri,
    String destinationName,
  );
}

class SafGatewayRecoveryException implements Exception {
  const SafGatewayRecoveryException({
    required this.operation,
    required this.recoveryUri,
    required this.operationError,
    required this.recoveryError,
  });

  final String operation;
  final String recoveryUri;
  final Object operationError;
  final Object recoveryError;

  @override
  String toString() =>
      '$operation failed: $operationError; cleanup failed for '
      '$recoveryUri: $recoveryError';
}

typedef SafExclusiveDirectoryCreator = Future<String> Function({
  required String parentUri,
  required String name,
});

class PluginSafWorkspaceGateway
    implements SafWorkspaceGateway, SafFileManagerGateway, SafWorkspaceCopyWithNameGateway {
  PluginSafWorkspaceGateway({
    Saf? saf,
    SafExclusiveDirectoryCreator? createExclusiveDirectory,
  })  : _saf = saf ?? Saf(),
        _createExclusiveDirectory =
            createExclusiveDirectory ??
            MobideSafNative.createExclusiveDirectory;

  final Saf _saf;
  final SafExclusiveDirectoryCreator _createExclusiveDirectory;

  SafWorkspaceEntry _mapDocument(
    SafDocumentFile file, {
    required String relativePath,
  }) {
    return SafWorkspaceEntry(
      uri: file.uri,
      name: file.name,
      isDirectory: file.isDir,
      relativePath: relativePath,
      length: file.length,
      lastModified: file.lastModified,
      mimeType: file.mimeType,
    );
  }

  @override
  Future<SafWorkspaceEntry?> pickDirectory() async {
    final directory = await _saf.pickDirectory(
      persistablePermission: true,
      writePermission: true,
    );
    if (directory == null) return null;

    return _mapDocument(directory, relativePath: '');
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
      yield _mapDocument(
        entry.file,
        relativePath: entry.relativePath,
      );
    }
  }

  @override
  Future<List<SafWorkspaceEntry>> listChildren(
    String directoryUri,
  ) async {
    final entries = await _saf.list(directoryUri);
    return List<SafWorkspaceEntry>.unmodifiable(
      entries.map(
        (file) => _mapDocument(
          file,
          relativePath: file.name,
        ),
      ),
    );
  }

  @override
  Future<SafWorkspaceEntry?> stat(String uri) async {
    final file = await _saf.stat(uri);
    if (file == null) return null;

    return _mapDocument(file, relativePath: file.name);
  }

  @override
  Future<SafWorkspaceEntry?> child(
    String rootUri,
    List<String> pathSegments,
  ) async {
    final file = await _saf.child(rootUri, pathSegments);
    if (file == null) return null;

    return _mapDocument(
      file,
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
  Future<SafWorkspaceEntry> createDirectory(
    String parentUri,
    String name,
  ) async {
    final existing = await _saf.child(parentUri, [name]);
    if (existing != null) {
      throw StateError('An item with this name already exists: $name');
    }

    final directoryUri = await _createExclusiveDirectory(
      parentUri: parentUri,
      name: name,
    );

    try {
      final directory = await _saf.stat(directoryUri);
      if (directory == null || !directory.isDir || directory.name != name) {
        throw StateError(
          'The storage provider did not create the requested directory.',
        );
      }

      return _mapDocument(directory, relativePath: name);
    } catch (error, stackTrace) {
      try {
        await _saf.delete(directoryUri);
      } catch (recoveryError) {
        throw SafGatewayRecoveryException(
          operation: 'createDirectory',
          recoveryUri: directoryUri,
          operationError: error,
          recoveryError: recoveryError,
        );
      }

      Error.throwWithStackTrace(error, stackTrace);
    }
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
      final operationError = StateError(
        'The storage provider changed the requested file name.',
      );

      try {
        await _saf.delete(created.uri);
      } catch (recoveryError) {
        throw SafGatewayRecoveryException(
          operation: 'createText',
          recoveryUri: created.uri,
          operationError: operationError,
          recoveryError: recoveryError,
        );
      }

      throw operationError;
    }

    return _mapDocument(created, relativePath: fileName);
  }

  @override
  Future<SafWorkspaceEntry> createFile(
    String parentUri,
    String name,
    String content,
  ) {
    return createText(parentUri, name, content);
  }

  @override
  Future<SafWorkspaceEntry> createFileBytes(
    String parentUri,
    String name,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) async {
    final payload = Uint8List.fromList(bytes);
    final existing = await _saf.child(parentUri, [name]);
    if (existing != null) {
      throw StateError('File already exists: $name');
    }

    final created = await _saf.writeFileStream(
      parentUri,
      name,
      mimeType,
      Stream<List<int>>.value(payload),
      overwrite: false,
    );

    Object? verificationError;

    try {
      final persisted = await _saf.stat(created.uri);

      if (created.name != name ||
          created.isDir ||
          persisted == null ||
          persisted.name != name ||
          persisted.isDir ||
          persisted.length != payload.length) {
        verificationError = StateError(
          'The storage provider did not persist the requested file '
          'with the expected name and size.',
        );
      } else {
        return _mapDocument(persisted, relativePath: name);
      }
    } catch (error) {
      verificationError = error;
    }

    try {
      await _saf.delete(created.uri);
    } catch (recoveryError) {
      throw SafGatewayRecoveryException(
        operation: 'createFileBytes',
        recoveryUri: created.uri,
        operationError: verificationError,
        recoveryError: recoveryError,
      );
    }

    throw StateError(
      'The storage provider could not verify the created file: '
      '$verificationError',
    );
  }

  @override
  Future<SafWorkspaceEntry> rename(
    String uri,
    String newName,
  ) async {
    final renamed = await _saf.rename(uri, newName);
    return _mapDocument(renamed, relativePath: newName);
  }

  static int _temporaryDirectoryCounter = 0;

  String _nextTemporaryDirectoryName() {
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final counter = _temporaryDirectoryCounter++;
    return '.mobide-copy-$timestamp-$counter';
  }

  Future<SafDocumentFile> _copySafDocument(
    SafDocumentFile source,
    String destinationDirectoryUri, {
    String? destinationName,
  }) async {
    final targetName = destinationName ?? source.name;
    final existing = await _saf.child(
      destinationDirectoryUri,
      [targetName],
    );

    if (existing != null) {
      throw StateError(
        'An item with this name already exists: $targetName',
      );
    }

    if (!source.isDir) {
      final stream = await _saf.readFileStream(source.uri);
      return _saf.writeFileStream(
        destinationDirectoryUri,
        targetName,
        source.mimeType ?? 'application/octet-stream',
        stream,
        overwrite: false,
      );
    }

    final temporaryName = _nextTemporaryDirectoryName();
    final temporaryUri = await _createExclusiveDirectory(
      parentUri: destinationDirectoryUri,
      name: temporaryName,
    );

    try {
      final temporaryDirectory = await _saf.stat(temporaryUri);

      if (temporaryDirectory == null || !temporaryDirectory.isDir) {
        throw StateError(
          'The native SAF operation did not return a valid directory.',
        );
      }

      final children = await _saf.list(source.uri);

      for (final child in children) {
        await _copySafDocument(child, temporaryUri);
      }

      // Publish the directory only after every descendant was copied.
      return await _saf.rename(temporaryUri, targetName);
    } catch (error, stackTrace) {
      try {
        await _saf.delete(temporaryUri);
      } catch (recoveryError) {
        throw SafGatewayRecoveryException(
          operation: 'copyDirectory',
          recoveryUri: temporaryUri,
          operationError: error,
          recoveryError: recoveryError,
        );
      }

      Error.throwWithStackTrace(error, stackTrace);
    }

  }
  @override
  Future<SafWorkspaceEntry> copy(
    String uri,
    String destinationDirectoryUri,
  ) async {
    final source = await _saf.stat(uri);
    if (source == null) {
      throw StateError('Source item does not exist: $uri');
    }

    final destination = await _saf.stat(destinationDirectoryUri);
    if (destination == null || !destination.isDir) {
      throw StateError(
        'Copy destination is not a directory: $destinationDirectoryUri',
      );
    }

    final copied = await _copySafDocument(
      source,
      destinationDirectoryUri,
    );

    return _mapDocument(copied, relativePath: copied.name);
  }

  @override
  Future<SafWorkspaceEntry> copyAs(
    String uri,
    String destinationDirectoryUri,
    String destinationName,
  ) async {
    final source = await _saf.stat(uri);
    if (source == null) {
      throw StateError('Source item does not exist: $uri');
    }

    final destination = await _saf.stat(destinationDirectoryUri);
    if (destination == null || !destination.isDir) {
      throw StateError(
        'Copy destination is not a directory: $destinationDirectoryUri',
      );
    }

    final copied = await _copySafDocument(
      source,
      destinationDirectoryUri,
      destinationName: destinationName,
    );
    return _mapDocument(copied, relativePath: copied.name);
  }

  @override
  Future<SafWorkspaceEntry> move(
    String uri,
    String destinationDirectoryUri,
  ) async {
    final moved = await _saf.moveTo(uri, destinationDirectoryUri);
    return _mapDocument(moved, relativePath: moved.name);
  }

  @override
  Future<void> delete(String uri) => _saf.delete(uri);
}
