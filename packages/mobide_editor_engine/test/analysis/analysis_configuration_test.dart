import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:test/test.dart';

void main() {
  group('AnalysisConfiguration', () {
    test('stores normalized workspace and SDK paths', () {
      final configuration = AnalysisConfiguration(
        workspaceRoot: '/mobide/project',
        sdkPath: '/dart-sdk',
      );

      expect(configuration.workspaceRoot, '/mobide/project');
      expect(configuration.sdkPath, '/dart-sdk');
      expect(
        configuration.packageConfigPath,
        '/mobide/project/.dart_tool/package_config.json',
      );
    });

    test('rejects a relative workspace path', () {
      expect(
        () => AnalysisConfiguration(
          workspaceRoot: 'mobide/project',
          sdkPath: '/dart-sdk',
        ),
        throwsArgumentError,
      );
    });

    test('rejects a non-normalized SDK path', () {
      expect(
        () => AnalysisConfiguration(
          workspaceRoot: '/mobide/project',
          sdkPath: '/dart-sdk/../dart-sdk',
        ),
        throwsArgumentError,
      );
    });

    test('rejects an empty SDK path', () {
      expect(
        () => AnalysisConfiguration(
          workspaceRoot: '/mobide/project',
          sdkPath: '',
        ),
        throwsArgumentError,
      );
    });
  });
}
