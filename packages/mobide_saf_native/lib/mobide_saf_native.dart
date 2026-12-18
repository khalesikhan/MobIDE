import 'package:flutter/services.dart';

/// Provides native Android SAF operations required by MobIDE.
class MobideSafNative {
  MobideSafNative._();

  static const MethodChannel _channel = MethodChannel(
    'mobide_saf_native',
  );

  /// Creates a new directory inside [parentUri].
  ///
  /// Returns the exact URI reported by Android for the created directory.
  /// Throws [PlatformException] if creation fails.
  static Future<String> createExclusiveDirectory({
    required String parentUri,
    required String name,
  }) async {
    if (parentUri.trim().isEmpty) {
      throw ArgumentError.value(parentUri, 'parentUri');
    }

    if (name.trim().isEmpty || name.contains('/') || name.contains('\\')) {
      throw ArgumentError.value(name, 'name');
    }

    final uri = await _channel.invokeMethod<String>(
      'createExclusiveDirectory',
      <String, Object>{
        'parentUri': parentUri,
        'name': name,
      },
    );

    if (uri == null || uri.isEmpty) {
      throw StateError(
        'Android returned an empty URI for the created directory.',
      );
    }

    return uri;
  }
}
