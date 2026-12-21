import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../domain/flutter_project_installation.dart';

/// Loads the bundled Flutter project template from the application assets.
class AssetFlutterTemplateSource implements FlutterTemplateSource {
  AssetFlutterTemplateSource({AssetBundle? bundle})
      : _bundle = bundle ?? rootBundle;

  static const String assetPath =
      'assets/templates/flutter-template-3.50.3.zip';

  final AssetBundle _bundle;

  @override
  Future<Uint8List> loadTemplate() async {
    final data = await _bundle.load(assetPath);

    return data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
  }
}
