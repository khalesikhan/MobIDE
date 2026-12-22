import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/data/saf_template_writer.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';

void main() {
  late _FakeWorkspaceGateway workspace;
  late _FakeFileManagerGateway fileManager;
  late GatewaySafTemplateWriter writer;

  setUp(() {
    workspace = _FakeWorkspaceGateway();
    fileManager = _FakeFileManagerGateway();
    writer = GatewaySafTemplateWriter(
      workspaceGateway: workspace,
      fileManagerGateway: fileManager,
    );
  });

  group('GatewaySafTemplateWriter', () {
    test('creates and verifies a directory', () async {
      const uri = 'content://root/project/lib';
      workspace.directoryUri = uri;
      fileManager.statResult = _entry(
        uri: uri,
        name: 'lib',
        isDirectory: true,
      );

      final result = await writer.ensureDirectory(
        'content://root',
        ['project', 'lib'],
      );

      expect(result, uri);
      expect(workspace.ensureDirectoryCalls, 1);
      expect(fileManager.statUris, [uri]);
    });

    test('rejects a non-SAF root URI', () async {
      await expectLater(
        writer.ensureDirectory('/storage/project', ['lib']),
        throwsArgumentError,
      );

      expect(workspace.ensureDirectoryCalls, 0);
    });

    test('rejects unsafe directory segments', () async {
      await expectLater(
        writer.ensureDirectory('content://root', ['..', 'escape']),
        throwsArgumentError,
      );

      expect(workspace.ensureDirectoryCalls, 0);
    });

    test('rejects a directory stat result with a different URI', () async {
      workspace.directoryUri = 'content://root/other';
      fileManager.statResult = _entry(
        uri: 'content://root/unexpected',
        name: 'other',
        isDirectory: true,
      );

      await expectLater(
        writer.ensureDirectory('content://root', ['other']),
        throwsStateError,
      );
    });

    test('rejects a directory result that is not a directory', () async {
      workspace.directoryUri = 'content://root/lib';
      fileManager.statResult = _entry(
        uri: 'content://root/lib',
        name: 'lib',
        isDirectory: false,
      );

      await expectLater(
        writer.ensureDirectory('content://root', ['lib']),
        throwsStateError,
      );
    });

    test('writes exact binary bytes into a verified directory', () async {
      const directoryUri = 'content://root/project';
      final bytes = Uint8List.fromList([0, 1, 127, 128, 255]);

      fileManager.statResult = _entry(
        uri: directoryUri,
        name: 'project',
        isDirectory: true,
      );
      fileManager.createdEntry = _entry(
        uri: '$directoryUri/icon.bin',
        name: 'icon.bin',
        isDirectory: false,
        length: bytes.length,
      );

      await writer.writeFile(directoryUri, 'icon.bin', bytes);

      expect(fileManager.statUris, [directoryUri]);
      expect(fileManager.createFileCalls, 1);
      expect(fileManager.createdBytes, bytes);
      expect(fileManager.createdParentUri, directoryUri);
      expect(fileManager.createdName, 'icon.bin');
      expect(fileManager.deletedUris, isEmpty);
    });

    test('rejects an invalid file name before storage access', () async {
      await expectLater(
        writer.writeFile('content://root', '../escape.bin', [1, 2, 3]),
        throwsArgumentError,
      );

      expect(fileManager.statCalls, 0);
      expect(fileManager.createFileCalls, 0);
    });

    test('rejects a destination that does not exist', () async {
      fileManager.statResult = null;

      await expectLater(
        writer.writeFile('content://root/missing', 'file.bin', [1]),
        throwsStateError,
      );

      expect(fileManager.createFileCalls, 0);
    });

    test('rejects a destination stat result with a different URI', () async {
      fileManager.statResult = _entry(
        uri: 'content://root/unexpected',
        name: 'project',
        isDirectory: true,
      );

      await expectLater(
        writer.writeFile('content://root/project', 'file.bin', [1]),
        throwsStateError,
      );

      expect(fileManager.createFileCalls, 0);
    });

    test('rejects a destination that is a file', () async {
      fileManager.statResult = _entry(
        uri: 'content://root/file',
        name: 'file',
        isDirectory: false,
      );

      await expectLater(
        writer.writeFile('content://root/file', 'output.bin', [1]),
        throwsStateError,
      );

      expect(fileManager.createFileCalls, 0);
    });

    test('deletes a created entry when its metadata is incorrect', () async {
      fileManager.statResult = _entry(
        uri: 'content://root',
        name: 'root',
        isDirectory: true,
      );
      fileManager.createdEntry = _entry(
        uri: 'content://root/renamed.bin',
        name: 'renamed.bin',
        isDirectory: false,
        length: 3,
      );

      await expectLater(
        writer.writeFile('content://root', 'expected.bin', [1, 2, 3]),
        throwsStateError,
      );

      expect(fileManager.deletedUris, ['content://root/renamed.bin']);
    });

    test('preserves recovery information when cleanup fails', () async {
      fileManager.statResult = _entry(
        uri: 'content://root',
        name: 'root',
        isDirectory: true,
      );
      fileManager.createdEntry = _entry(
        uri: 'content://root/wrong.bin',
        name: 'wrong.bin',
        isDirectory: false,
        length: 1,
      );
      fileManager.deleteError = StateError('cleanup failed');

      await expectLater(
        writer.writeFile('content://root', 'expected.bin', [1, 2, 3]),
        throwsA(
          isA<SafGatewayRecoveryException>()
              .having(
                (error) => error.operation,
                'operation',
                'writeTemplateFile',
              )
              .having(
                (error) => error.recoveryUri,
                'recoveryUri',
                'content://root/wrong.bin',
              )
              .having(
                (error) => error.operationError,
                'operationError',
                isA<StateError>(),
              )
              .having(
                (error) => error.recoveryError.toString(),
                'recoveryError',
                contains('cleanup failed'),
              ),
        ),
      );
    });

    test('does not send an invalid created URI to delete', () async {
      fileManager.statResult = _entry(
        uri: 'content://root',
        name: 'root',
        isDirectory: true,
      );
      fileManager.createdEntry = _entry(
        uri: '/invalid/file.bin',
        name: 'file.bin',
        isDirectory: false,
        length: 3,
      );

      await expectLater(
        writer.writeFile('content://root', 'file.bin', [1, 2, 3]),
        throwsA(
          isA<SafGatewayRecoveryException>().having(
            (error) => error.recoveryUri,
            'recoveryUri',
            '/invalid/file.bin',
          ),
        ),
      );

      expect(fileManager.deletedUris, isEmpty);
    });
  });
}

SafWorkspaceEntry _entry({
  required String uri,
  required String name,
  required bool isDirectory,
  int length = 0,
}) {
  return SafWorkspaceEntry(
    uri: uri,
    name: name,
    isDirectory: isDirectory,
    relativePath: name,
    length: length,
  );
}

class _FakeWorkspaceGateway implements SafWorkspaceGateway {
  String directoryUri = 'content://root/project';
  int ensureDirectoryCalls = 0;

  @override
  Future<String> ensureDirectory(
    String rootUri,
    List<String> pathSegments,
  ) async {
    ensureDirectoryCalls++;
    return directoryUri;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFileManagerGateway implements SafFileManagerGateway {
  SafWorkspaceEntry? statResult;
  SafWorkspaceEntry createdEntry = _entry(
    uri: 'content://root/file.bin',
    name: 'file.bin',
    isDirectory: false,
  );

  Object? deleteError;
  int statCalls = 0;
  final List<String> statUris = [];
  int createFileCalls = 0;
  String? createdParentUri;
  String? createdName;
  Uint8List? createdBytes;
  final List<String> deletedUris = [];

  @override
  Future<SafWorkspaceEntry?> stat(String uri) async {
    statCalls++;
    statUris.add(uri);
    return statResult;
  }

  @override
  Future<SafWorkspaceEntry> createFileBytes(
    String parentUri,
    String name,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) async {
    createFileCalls++;
    createdParentUri = parentUri;
    createdName = name;
    createdBytes = Uint8List.fromList(bytes);
    return createdEntry;
  }

  @override
  Future<void> delete(String uri) async {
    deletedUris.add(uri);
    if (deleteError != null) {
      throw deleteError!;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
