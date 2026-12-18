import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide_saf_native/mobide_saf_native.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('mobide_saf_native');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('creates a directory and returns the exact Android URI', () async {
    const expectedUri =
        'content://com.android.externalstorage.documents/tree/primary%3ADocuments/document/primary%3ADocuments%2F.mobide-copy';

    MethodCall? receivedCall;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      receivedCall = call;
      return expectedUri;
    });

    final result = await MobideSafNative.createExclusiveDirectory(
      parentUri: 'content://parent',
      name: '.mobide-copy',
    );

    expect(result, expectedUri);
    expect(receivedCall?.method, 'createExclusiveDirectory');
    expect(
      receivedCall?.arguments,
      <String, Object>{
        'parentUri': 'content://parent',
        'name': '.mobide-copy',
      },
    );
  });

  test('rejects an empty parent URI before calling Android', () async {
    var channelCalled = false;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      channelCalled = true;
      return 'content://created';
    });

    await expectLater(
      MobideSafNative.createExclusiveDirectory(
        parentUri: ' ',
        name: 'folder',
      ),
      throwsArgumentError,
    );

    expect(channelCalled, isFalse);
  });

  test('rejects directory names containing path separators', () async {
    await expectLater(
      MobideSafNative.createExclusiveDirectory(
        parentUri: 'content://parent',
        name: 'folder/child',
      ),
      throwsArgumentError,
    );

    await expectLater(
      MobideSafNative.createExclusiveDirectory(
        parentUri: 'content://parent',
        name: r'folder\child',
      ),
      throwsArgumentError,
    );
  });

  test('rejects an empty directory name', () async {
    await expectLater(
      MobideSafNative.createExclusiveDirectory(
        parentUri: 'content://parent',
        name: '  ',
      ),
      throwsArgumentError,
    );
  });

  test('rejects an empty URI returned by Android', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => '');

    await expectLater(
      MobideSafNative.createExclusiveDirectory(
        parentUri: 'content://parent',
        name: 'folder',
      ),
      throwsStateError,
    );
  });
}
