import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/application/saf_project_controller.dart';
import 'package:mobide/features/projects/data/saf_project_repository.dart';
import 'package:mobide/features/projects/domain/flutter_project_installation.dart';

void main() {
  group('SafProjectController.installFlutterProject', () {
    test('preserves successful installation when recent refresh fails',
        () async {
      final installer = _SuccessfulInstaller();
      final repository = SafProjectRepository(
        preferences: _ThrowingPreferences(),
      );
      final controller = SafProjectController(
        repository: repository,
        installer: installer,
      );
      addTearDown(controller.dispose);

      const metadata = ProjectMetadata(
        displayName: 'My App',
        directoryName: 'my_app',
        packageName: 'my_app',
        organization: 'com.example',
      );

      final result = await controller.installFlutterProject(
        metadata: metadata,
        destinationDirectoryUri: 'content://tree/root',
      );

      expect(result, isNotNull);
      expect(result!.isSuccess, isTrue);
      expect(result.error, isNull);
      expect(result.projectName, 'My App');
      expect(
        result.projectUri,
        'content://tree/root/my_app',
      );
      expect(installer.receivedMetadata, same(metadata));
      expect(
        installer.receivedDestinationUri,
        'content://tree/root',
      );
      expect(controller.isCreatingProject, isFalse);
      expect(controller.errorMessage, isNull);
    });
  });
}

class _ThrowingPreferences implements SafProjectPreferences {
  @override
  Future<String?> getString(String key) async {
    throw StateError('Simulated recent-project read failure.');
  }

  @override
  Future<void> setString(String key, String value) async {}
}

class _SuccessfulInstaller implements FlutterProjectInstaller {
  ProjectMetadata? receivedMetadata;
  String? receivedDestinationUri;

  @override
  Future<ProjectInstallResult> install(
    ProjectMetadata metadata, {
    required String destinationDirectoryUri,
    void Function(double progress)? onProgress,
  }) async {
    receivedMetadata = metadata;
    receivedDestinationUri = destinationDirectoryUri;

    return const ProjectInstallResult.success(
      projectName: 'My App',
      projectUri: 'content://tree/root/my_app',
    );
  }
}
