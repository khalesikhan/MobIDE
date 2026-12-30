import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:saf/saf.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SafPlatform originalPlatform;
  late _FakeSafPlatform platform;
  late PluginSafWorkspaceGateway gateway;

  setUp(() {
    originalPlatform = SafPlatform.instance;
    platform = _FakeSafPlatform();
    SafPlatform.instance = platform;
    gateway = PluginSafWorkspaceGateway(saf: Saf());
  });

  tearDown(() {
    SafPlatform.instance = originalPlatform;
  });

  test('lists children and preserves directory metadata', () async {
    platform.listResult = [
      _document(
        uri: 'content://root/lib',
        name: 'lib',
        length: 0,
        isDir: true,
      ),
      _document(
        uri: 'content://root/main.dart',
        name: 'main.dart',
        length: 12,
        mimeType: 'text/x-dart',
      ),
    ];

    final entries = await gateway.listChildren('content://root');

    expect(platform.listedDirectory, 'content://root');
    expect(entries.map((entry) => entry.name).toList(), ['lib', 'main.dart']);
    expect(entries.map((entry) => entry.relativePath).toList(), [
      'lib',
      'main.dart',
    ]);
    expect(entries.map((entry) => entry.isDirectory).toList(), [true, false]);
    expect(entries.first.length, 0);
    expect(entries.first.mimeType, isNull);
    expect(entries.last.length, 12);
    expect(entries.last.mimeType, 'text/x-dart');
    expect(
      () => entries.add(entries.first),
      throwsUnsupportedError,
    );
  });

  test('writes binary bytes and preserves file metadata', () async {
    final bytes = Uint8List.fromList([0, 1, 127, 128, 255]);

    platform.writeResult = _document(
      uri: 'content://root/template.zip',
      name: 'template.zip',
      length: bytes.length,
      mimeType: 'application/zip',
    );

    final result = await gateway.createFileBytes(
      'content://root',
      'template.zip',
      bytes,
      mimeType: 'application/zip',
    );

    expect(platform.writeCalls, 1);
    expect(platform.writtenBytes, bytes);
    expect(platform.writeDirectory, 'content://root');
    expect(platform.writeName, 'template.zip');
    expect(platform.writeMime, 'application/zip');
    expect(platform.writeOverwrite, isFalse);
    expect(result.name, 'template.zip');
    expect(result.length, bytes.length);
    expect(result.mimeType, 'application/zip');
    expect(platform.deletedUris, isEmpty);
  });

  test('snapshots input bytes before asynchronous storage lookup', () async {
    final bytes = Uint8List.fromList([0, 1, 127, 128, 255]);
    final allowStreamConsumption = Completer<void>();
    final streamConsumptionStarted = Completer<void>();
    platform.streamConsumptionGate = allowStreamConsumption.future;
    platform.streamConsumptionStarted = streamConsumptionStarted;

    platform.writeResult = _document(
      uri: 'content://root/template.zip',
      name: 'template.zip',
      length: bytes.length,
    );

    final pending = gateway.createFileBytes(
      'content://root',
      'template.zip',
      bytes,
    );

    await streamConsumptionStarted.future;
    bytes.fillRange(0, bytes.length, 42);
    allowStreamConsumption.complete();

    await pending;

    expect(platform.writtenBytes, [0, 1, 127, 128, 255]);
  });

  test('rejects an existing destination before writing', () async {
    platform.existingChild = _document(
      uri: 'content://root/template.zip',
      name: 'template.zip',
      length: 10,
    );

    await expectLater(
      gateway.createFileBytes(
        'content://root',
        'template.zip',
        Uint8List.fromList([1, 2, 3]),
      ),
      throwsStateError,
    );

    expect(platform.writeCalls, 0);
  });

  test('copies a file using the requested destination name', () async {
    platform.statResults.addAll({
      'content://root/screen.dart': _document(
        uri: 'content://root/screen.dart',
        name: 'screen.dart',
        length: 12,
        mimeType: 'text/x-dart',
      ),
      'content://root': _document(
        uri: 'content://root',
        name: 'root',
        length: 0,
        isDir: true,
      ),
    });
    platform.writeResult = _document(
      uri: 'content://root/screen_copy_01.dart',
      name: 'screen_copy_01.dart',
      length: 12,
      mimeType: 'text/x-dart',
    );

    final copied = await gateway.copyAs(
      'content://root/screen.dart',
      'content://root',
      'screen_copy_01.dart',
    );

    expect(platform.readUri, 'content://root/screen.dart');
    expect(platform.readCalls, 1);
    expect(platform.writtenBytes, [1, 2, 3]);
    expect(platform.writeCalls, 1);
    expect(platform.writeDirectory, 'content://root');
    expect(platform.writeName, 'screen_copy_01.dart');
    expect(platform.writeMime, 'text/x-dart');
    expect(platform.writeOverwrite, isFalse);
    expect(copied.name, 'screen_copy_01.dart');
    expect(copied.relativePath, 'screen_copy_01.dart');
    expect(platform.deletedUris, isEmpty);
  });

  test('does not overwrite an existing custom copy destination', () async {
    platform.statResults.addAll({
      'content://root/screen.dart': _document(
        uri: 'content://root/screen.dart',
        name: 'screen.dart',
        length: 12,
        mimeType: 'text/x-dart',
      ),
      'content://root': _document(
        uri: 'content://root',
        name: 'root',
        length: 0,
        isDir: true,
      ),
    });
    platform.existingChild = _document(
      uri: 'content://root/screen_copy_01.dart',
      name: 'screen_copy_01.dart',
      length: 12,
    );

    await expectLater(
      gateway.copyAs(
        'content://root/screen.dart',
        'content://root',
        'screen_copy_01.dart',
      ),
      throwsStateError,
    );

    expect(platform.writeCalls, 0);
  });

  test('deletes a provider-renamed file', () async {
    platform.writeResult = _document(
      uri: 'content://root/template (1).zip',
      name: 'template (1).zip',
      length: 3,
    );

    await expectLater(
      gateway.createFileBytes(
        'content://root',
        'template.zip',
        Uint8List.fromList([1, 2, 3]),
      ),
      throwsStateError,
    );

    expect(
      platform.deletedUris,
      ['content://root/template (1).zip'],
    );
  });

  test('deletes the created file when stat throws', () async {
    platform.statError = StateError('stat failed');

    await expectLater(
      gateway.createFileBytes(
        'content://root',
        'template.zip',
        Uint8List.fromList([1, 2, 3]),
      ),
      throwsStateError,
    );

    expect(platform.deletedUris, ['content://root/template.zip']);
  });

  test('deletes the created file when persisted size is incorrect', () async {
    platform.writeResult = _document(
      uri: 'content://root/template.zip',
      name: 'template.zip',
      length: 3,
    );
    platform.statResult = _document(
      uri: 'content://root/template.zip',
      name: 'template.zip',
      length: 2,
    );

    await expectLater(
      gateway.createFileBytes(
        'content://root',
        'template.zip',
        Uint8List.fromList([1, 2, 3]),
      ),
      throwsStateError,
    );

    expect(platform.deletedUris, ['content://root/template.zip']);
  });

  test('deletes the created file when stat cannot find it', () async {
    platform.statReturnsNull = true;

    await expectLater(
      gateway.createFileBytes(
        'content://root',
        'template.zip',
        Uint8List.fromList([1, 2, 3]),
      ),
      throwsStateError,
    );

    expect(platform.deletedUris, ['content://root/template.zip']);
  });

  test('deletes the created entry when provider returns a directory', () async {
    platform.writeResult = _document(
      uri: 'content://root/template.zip',
      name: 'template.zip',
      length: 3,
      isDir: true,
    );

    await expectLater(
      gateway.createFileBytes(
        'content://root',
        'template.zip',
        Uint8List.fromList([1, 2, 3]),
      ),
      throwsStateError,
    );

    expect(platform.deletedUris, ['content://root/template.zip']);
  });

  test('deletes the created file when stat returns a different name', () async {
    platform.statResult = _document(
      uri: 'content://root/template.zip',
      name: 'unexpected.zip',
      length: 3,
    );

    await expectLater(
      gateway.createFileBytes(
        'content://root',
        'template.zip',
        Uint8List.fromList([1, 2, 3]),
      ),
      throwsStateError,
    );

    expect(platform.deletedUris, ['content://root/template.zip']);
  });

  test('preserves recovery information when stat and cleanup fail', () async {
    platform.statError = StateError('stat failed');
    platform.deleteError = StateError('cleanup failed');

    await expectLater(
      gateway.createFileBytes(
        'content://root',
        'template.zip',
        Uint8List.fromList([1, 2, 3]),
      ),
      throwsA(
        isA<SafGatewayRecoveryException>()
            .having(
              (error) => error.operation,
              'operation',
              'createFileBytes',
            )
            .having(
              (error) => error.recoveryUri,
              'recoveryUri',
              'content://root/template.zip',
            ),
      ),
    );
  });

  test('preserves recovery information when cleanup fails', () async {
    platform.writeResult = _document(
      uri: 'content://root/template.zip',
      name: 'template.zip',
      length: 99,
    );
    platform.deleteError = StateError('cleanup failed');

    await expectLater(
      gateway.createFileBytes(
        'content://root',
        'template.zip',
        Uint8List.fromList([1, 2, 3]),
      ),
      throwsA(
        isA<SafGatewayRecoveryException>()
            .having((error) => error.operation, 'operation', 'createFileBytes')
            .having(
              (error) => error.recoveryUri,
              'recoveryUri',
              'content://root/template.zip',
            ),
      ),
    );
  });
}

SafDocumentFile _document({
  required String uri,
  required String name,
  required int length,
  bool isDir = false,
  String? mimeType,
}) {
  return SafDocumentFile(
    uri: uri,
    name: name,
    isDir: isDir,
    length: length,
    lastModified: 0,
    mimeType: isDir ? null : (mimeType ?? 'application/octet-stream'),
  );
}

class _FakeSafPlatform extends SafPlatform {
  SafDocumentFile? existingChild;
  List<SafDocumentFile> listResult = [];
  String? listedDirectory;

  SafDocumentFile writeResult = _document(
    uri: 'content://root/template.zip',
    name: 'template.zip',
    length: 0,
  );

  Object? deleteError;
  Object? statError;
  SafDocumentFile? statResult;
  final Map<String, SafDocumentFile> statResults = {};
  bool statReturnsNull = false;

  int readCalls = 0;
  String? readUri;
  int writeCalls = 0;
  String? writeDirectory;
  String? writeName;
  String? writeMime;
  bool? writeOverwrite;

  Future<void>? streamConsumptionGate;
  Completer<void>? streamConsumptionStarted;
  final List<int> writtenBytes = [];
  final List<String> deletedUris = [];

  @override
  Future<List<SafDocumentFile>> list(String dirUri) async {
    listedDirectory = dirUri;
    return listResult;
  }

  @override
  Future<SafDocumentFile?> child(
    String dirUri,
    List<String> names,
  ) async {
    return existingChild;
  }

  @override
  Future<Stream<Uint8List>> readFileStream(
    String uri, {
    int? start,
    int bufferSize = 4194304,
  }) async {
    readCalls++;
    readUri = uri;
    return Stream.value(Uint8List.fromList([1, 2, 3]));
  }

  @override
  Future<SafDocumentFile> writeFileStream(
    String dirUri,
    String name,
    String mime,
    Stream<List<int>> source, {
    bool overwrite = false,
    bool append = false,
  }) async {
    writeCalls++;
    writeDirectory = dirUri;
    writeName = name;
    writeMime = mime;
    writeOverwrite = overwrite;

    streamConsumptionStarted?.complete();
    await streamConsumptionGate;
    await for (final chunk in source) {
      writtenBytes.addAll(chunk);
    }

    return writeResult;
  }

  @override
  Future<SafDocumentFile?> stat(String uri) async {
    if (statError != null) {
      throw statError!;
    }
    if (statReturnsNull) {
      return null;
    }
    final mappedResult = statResults[uri];
    if (mappedResult != null) return mappedResult;
    final result = statResult ?? writeResult;
    return uri == result.uri ? result : null;
  }

  @override
  Future<void> delete(String uri) async {
    deletedUris.add(uri);
    if (deleteError != null) {
      throw deleteError!;
    }
  }
}
