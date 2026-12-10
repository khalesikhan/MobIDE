import 'package:path/path.dart' as p;

/// Immutable configuration for Dart project analysis.
class AnalysisConfiguration {
  AnalysisConfiguration({
    required String workspaceRoot,
    required String sdkPath,
  })  : workspaceRoot = _validateAbsolutePath(
          workspaceRoot,
          'workspaceRoot',
        ),
        sdkPath = _validateAbsolutePath(
          sdkPath,
          'sdkPath',
        );

  final String workspaceRoot;
  final String sdkPath;

  /// Expected location of the workspace package configuration.
  ///
  /// The file is optional. Analyzer discovers it through the resource
  /// provider when it exists in the workspace.
  String get packageConfigPath => p.join(
        workspaceRoot,
        '.dart_tool',
        'package_config.json',
      );

  static String _validateAbsolutePath(String value, String name) {
    if (value.trim().isEmpty ||
        !p.context.isAbsolute(value) ||
        p.context.normalize(value) != value) {
      throw ArgumentError.value(
        value,
        name,
        'Path must be absolute and normalized.',
      );
    }

    return value;
  }
}
