import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/data/asset_flutter_template_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads the bundled Flutter template from its asset path', () async {
    const expected = <int>[80, 75, 3, 4, 1, 2, 3];
    String? requestedPath;

    final bundle = _FakeAssetBundle((key) {
      requestedPath = key;

      final buffer = Uint8List.fromList([
        99,
        98,
        ...expected,
        97,
      ]);

      return ByteData.view(
        buffer.buffer,
        2,
        expected.length,
      );
    });

    final source = AssetFlutterTemplateSource(bundle: bundle);
    final result = await source.loadTemplate();

    expect(
      requestedPath,
      AssetFlutterTemplateSource.assetPath,
    );
    expect(result, expected);
  });
}

class _FakeAssetBundle extends CachingAssetBundle {
  _FakeAssetBundle(this._loadData);

  final ByteData Function(String key) _loadData;

  @override
  Future<ByteData> load(String key) async => _loadData(key);
}
