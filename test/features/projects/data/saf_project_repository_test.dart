import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/data/flutter_project_metadata_updater.dart';
import 'package:mobide/features/projects/data/flutter_project_metadata_extractor.dart';
import 'package:mobide/features/projects/data/saf_project_repository.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';
import 'package:mobide/features/projects/domain/flutter_project_installation.dart';
import 'package:mobide/features/projects/domain/project_technical_metadata.dart';
import 'package:mobide/features/projects/domain/project_technical_metadata_update.dart';
import 'package:mobide/features/projects/domain/project_metadata_extraction.dart';

void main() {
  late _FakeGateway gateway;
  late _MemoryPreferences preferences;
  late SafProjectRepository repository;

  setUp(() {
    gateway = _FakeGateway();
    preferences = _MemoryPreferences();
    repository = SafProjectRepository(
      gateway: gateway,
      preferences: preferences,
    );
  });

  test('selecting a location does not remember a project', () async {
    final location = await repository.pickProjectLocation();

    expect(location, isNotNull);
    expect(await repository.loadRecentProjects(), isEmpty);
  });

  test('creates a dedicated project folder under the selected location',
      () async {
    final location = await repository.pickProjectLocation();

    final record = await repository.createProject(
      name: '  My Dart App  ',
      location: location!,
      languageId: 'dart',
    );

    expect(record.displayName, 'My Dart App');
    expect(record.uri, 'content://mobide/project/my_dart_app');
    expect(
      gateway.createdFiles[
          'content://mobide/project/my_dart_app/main.dart'],
      contains("void main()"),
    );
    expect((await repository.loadRecentProjects()).single.uri, record.uri);
  });

  test('does not create a project when its folder already exists', () async {
    gateway.directories['content://mobide/project/existing'] =
        SafWorkspaceEntry(
      uri: 'content://mobide/project/existing',
      name: 'existing',
      isDirectory: true,
      relativePath: 'existing',
    );

    final location = await repository.pickProjectLocation();

    await expectLater(
      repository.createProject(
        name: 'Existing',
        location: location!,
        languageId: 'dart',
      ),
      throwsStateError,
    );

    expect(
      gateway.directories.containsKey('content://mobide/project/existing'),
      isTrue,
    );
    expect(await repository.loadRecentProjects(), isEmpty);
  });

  test('rejects disabled languages', () async {
    final location = await repository.pickProjectLocation();

    await expectLater(
      repository.createProject(
        name: 'Python Project',
        location: location!,
        languageId: 'python',
      ),
      throwsStateError,
    );

    expect(gateway.createdFiles, isEmpty);
    expect(await repository.loadRecentProjects(), isEmpty);
  });

  test('rejects invalid project names', () async {
    final location = await repository.pickProjectLocation();

    for (final name in ['', '   ', '.', '..', 'bad/name', r'bad\name']) {
      await expectLater(
        repository.createProject(
          name: name,
          location: location!,
          languageId: 'dart',
        ),
        throwsArgumentError,
      );
    }

    expect(gateway.createdFiles, isEmpty);
  });

  test('removes the newly created file if recent-project storage fails',
      () async {
    preferences.failWrites = true;
    final location = await repository.pickProjectLocation();

    await expectLater(
      repository.createProject(
        name: 'Rollback Test',
        location: location!,
        languageId: 'dart',
      ),
      throwsStateError,
    );

    expect(gateway.createdFiles, isEmpty);
    expect(
      gateway.directories.containsKey(
        'content://mobide/project/rollback_test',
      ),
      isFalse,
    );
  });

  test('reports recovery failure when an incomplete project folder remains',
      () async {
    preferences.failWrites = true;
    const projectUri = 'content://mobide/project/rollback_recovery';
    gateway.failDeleteUri = projectUri;
    final location = await repository.pickProjectLocation();

    await expectLater(
      repository.createProject(
        name: 'Rollback Recovery',
        location: location!,
        languageId: 'dart',
      ),
      throwsA(isA<SafProjectCreationRecoveryException>()),
    );

    expect(gateway.directories.containsKey(projectUri), isTrue);
    expect(gateway.createdFiles, isEmpty);
    expect(await repository.loadRecentProjects(), isEmpty);
  });

  test('returns null when the user cancels folder selection', () async {
    gateway.selectedDirectory = null;

    expect(await repository.pickAndRememberProject(), isNull);
    expect(await repository.loadRecentProjects(), isEmpty);
  });

  test('remembers a selected directory with persisted access', () async {
    final record = await repository.pickAndRememberProject();

    expect(record, isNotNull);
    expect(record!.displayName, 'MobIDE');
    expect(record.uri, 'content://mobide/project');
    expect(record.hasAccess, isTrue);

    final recent = await repository.loadRecentProjects();
    expect(recent, hasLength(1));
    expect(recent.single.displayName, 'MobIDE');
    expect(recent.single.hasAccess, isTrue);
  });

  test('extracts and persists technical metadata when importing a project',
      () async {
    const root = 'content://mobide/project';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: imported_app\n',
      'android/app/build.gradle.kts': '''
namespace = "org.sample.namespace"
defaultConfig {
  applicationId = "org.sample.application"
}
''',
      'android/app/src/main/kotlin/org/sample/MainActivity.kt':
          'package org.sample.activity\n\nclass MainActivity\n',
    });

    final record = await repository.pickAndRememberProject();

    expect(record, isNotNull);
    expect(record!.technicalMetadata, isNotNull);
    expect(record.technicalMetadata!.dartPackageName, 'imported_app');
    expect(record.technicalMetadata!.androidNamespace, 'org.sample.namespace');
    expect(
      record.technicalMetadata!.androidApplicationId,
      'org.sample.application',
    );
    expect(record.technicalMetadata!.kotlinPackage, 'org.sample.activity');

    final recent = await repository.loadRecentProjects();
    expect(recent.single.technicalMetadata, record.technicalMetadata);
  });

  test('keeps partial extracted metadata without failing project import',
      () async {
    const root = 'content://mobide/project';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: partial_import\n',
    });

    final record = await repository.pickAndRememberProject();

    expect(record, isNotNull);
    expect(record!.technicalMetadata, isNotNull);
    expect(record.technicalMetadata!.dartPackageName, 'partial_import');
    expect(record.technicalMetadata!.androidNamespace, isNull);
    expect((await repository.loadRecentProjects()).single.uri, root);
  });

  test('does not save a directory without persisted access', () async {
    gateway.hasAccess = false;

    await expectLater(
      repository.pickAndRememberProject(),
      throwsStateError,
    );

    expect(await repository.loadRecentProjects(), isEmpty);
  });

  test('reports revoked access when loading recent projects', () async {
    await repository.pickAndRememberProject();
    gateway.hasAccess = false;

    final recent = await repository.loadRecentProjects();

    expect(recent, hasLength(1));
    expect(recent.single.hasAccess, isFalse);
  });

  test('moves a reselected project to the beginning without duplicates',
      () async {
    gateway.selectedDirectory = _directory('First');
    await repository.pickAndRememberProject();

    gateway.selectedDirectory = _directory('Second');
    await repository.pickAndRememberProject();

    gateway.selectedDirectory = _directory('First');
    await repository.pickAndRememberProject();

    final recent = await repository.loadRecentProjects();

    expect(recent.map((item) => item.displayName).toList(), ['First', 'Second']);
  });

  test('keeps only the twelve most recently selected projects', () async {
    for (var index = 0; index < 14; index++) {
      gateway.selectedDirectory = _directory('Project $index');
      await repository.pickAndRememberProject();
    }

    final recent = await repository.loadRecentProjects();

    expect(recent, hasLength(12));
    expect(recent.first.displayName, 'Project 13');
    expect(recent.last.displayName, 'Project 2');
  });

  test('registers an installed project in recent without duplicates', () async {
    const projectUri = 'content://mobide/project/installed_flutter_app';

    await repository.registerRecentProject(
      projectName: 'Installed Flutter App',
      projectUri: projectUri,
    );
    await repository.registerRecentProject(
      projectName: 'Renamed Display Name',
      projectUri: projectUri,
    );

    final recent = await repository.loadRecentProjects();

    expect(recent, hasLength(1));
    expect(recent.single.displayName, 'Renamed Display Name');
    expect(recent.single.uri, projectUri);
    expect(recent.single.hasAccess, isTrue);
  });

  test('extracts technical metadata when registering without explicit metadata',
      () async {
    const root = 'content://mobide/project/installed_flutter_app';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: installed_app\n',
      'android/app/build.gradle': '''
android {
  namespace "com.installed.namespace"
  defaultConfig {
    applicationId "com.installed.application"
  }
}
''',
      'android/app/src/main/kotlin/com/installed/MainActivity.kt':
          'package com.installed.activity\n\nclass MainActivity\n',
    });

    await repository.registerRecentProject(
      projectName: 'Installed App',
      projectUri: root,
    );

    final record = (await repository.loadRecentProjects()).single;
    expect(record.technicalMetadata, isNotNull);
    expect(record.technicalMetadata!.dartPackageName, 'installed_app');
    expect(
      record.technicalMetadata!.androidApplicationId,
      'com.installed.application',
    );
  });

  test('persists structured extraction results for incomplete imports',
      () async {
    const root = 'content://mobide/project/incomplete';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: [invalid\n',
    });

    await repository.registerRecentProject(
      projectName: 'Incomplete Import',
      projectUri: root,
    );

    final record = (await repository.loadRecentProjects()).single;
    expect(record.technicalMetadata, isNull);
    expect(record.metadataExtractionResult, isNotNull);
    expect(record.metadataExtractionResult!.hasErrors, isTrue);
    expect(
      record.metadataExtractionResult!.fileResults.single.status,
      ProjectMetadataFileStatus.invalid,
    );

    final decoded = SafProjectRecord.fromJson(record.toJson());
    expect(decoded, isNotNull);
    expect(decoded!.metadataExtractionResult!.hasErrors, isTrue);
    expect(
      decoded.metadataExtractionResult!.fileResults.single.status,
      ProjectMetadataFileStatus.invalid,
    );
  });

  test('allows display-name updates for incomplete imported projects',
      () async {
    const root = 'content://mobide/project/incomplete_display';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: [invalid\n',
    });
    await repository.registerRecentProject(
      projectName: 'Old Display Name',
      projectUri: root,
    );

    await repository.updateProjectInfo(
      root,
      displayName: 'New Display Name',
    );

    final record = (await repository.loadRecentProjects()).single;
    expect(record.displayName, 'New Display Name');
    expect(record.technicalMetadata, isNull);
    expect(record.metadataExtractionResult!.hasErrors, isTrue);
    expect(gateway.createdFiles['$root/pubspec.yaml'], 'name: [invalid\n');
  });

  test('updates known Dart package name without requiring platform files',
      () async {
    const root = 'content://mobide/project/dart_only';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: imported_app\n',
    });
    await repository.registerRecentProject(
      projectName: 'Imported App',
      projectUri: root,
    );

    await repository.updateProjectInfo(
        root,
        displayName: 'Imported App',
        technicalChanges: ProjectTechnicalMetadataUpdate(
          dartPackageName: 'renamed_dart_app',
        ),
      );

    final record = (await repository.loadRecentProjects()).single;
    expect(record.technicalMetadata?.dartPackageName, 'renamed_dart_app');
    expect(
      gateway.createdFiles['$root/pubspec.yaml'],
      'name: renamed_dart_app\n',
    );
  });

  test('preserves previously known identifiers when re-extraction is incomplete',
      () async {
    const root = 'content://mobide/project/preserve_metadata';
    await _seedFlutterProject(gateway, root);
    await repository.registerRecentProject(
      projectName: 'Imported App',
      projectUri: root,
      folderName: 'imported_app',
    );

    final before = (await repository.loadRecentProjects()).single;
    expect(before.technicalMetadata?.iosBundleIdentifier, isNotNull);

    gateway.unreadableFileUris.add(
      '$root/ios/Runner.xcodeproj/project.pbxproj',
    );

    await repository.updateProjectInfo(
        root,
        displayName: 'Imported App',
        technicalChanges: ProjectTechnicalMetadataUpdate(
          dartPackageName: 'renamed_imported_app',
        ),
      );

    final after = (await repository.loadRecentProjects()).single;
    expect(after.technicalMetadata?.dartPackageName, 'renamed_imported_app');
    expect(
      after.technicalMetadata?.iosBundleIdentifier,
      before.technicalMetadata?.iosBundleIdentifier,
    );
    expect(after.metadataExtractionResult?.hasErrors, isTrue);
  });

  test('preserves explicitly supplied technical metadata during registration',
      () async {
    const root = 'content://mobide/project/explicit_metadata';
    const supplied = ProjectTechnicalMetadata(
      dartPackageName: 'explicit_app',
      androidApplicationId: 'org.explicit.application',
    );

    await repository.registerRecentProject(
      projectName: 'Explicit App',
      projectUri: root,
      technicalMetadata: supplied,
    );

    final record = (await repository.loadRecentProjects()).single;
    expect(record.technicalMetadata, same(supplied));
  });

  test('ignores malformed JSON in recent project storage', () async {
    preferences.values['mobide.recent_projects'] = '{invalid json';

    final recent = await repository.loadRecentProjects();

    expect(recent, isEmpty);
  });


  test('skips invalid records while loading valid recent projects', () async {
    preferences.values['mobide.recent_projects'] =
        '[{"displayName":"","folderName":"invalid","uri":"content://invalid","lastOpenedAt":1},'
        '{"displayName":"Valid","folderName":"valid","uri":"content://mobide/valid","lastOpenedAt":1000}]';

    final recent = await repository.loadRecentProjects();

    expect(recent, hasLength(1));
    expect(recent.single.displayName, 'Valid');
    expect(recent.single.hasAccess, isTrue);
  });

  test('display-name changes do not rewrite project files', () async {
    const root = 'content://mobide/project/display_only';
    await _seedFlutterProject(gateway, root);
    await repository.registerRecentProject(
      projectName: 'Old App',
      projectUri: root,
      folderName: 'old_app',
      organization: 'com.example',
      packageName: 'old_app',
    );
    final originalFiles = Map<String, String>.from(gateway.createdFiles);

    await repository.updateProjectInfo(
      root,
      displayName: 'New Display Name',
    );

    final record = (await repository.loadRecentProjects()).single;
    expect(record.displayName, 'New Display Name');
    expect(record.folderName, 'old_app');
    expect(gateway.createdFiles, equals(originalFiles));
  });

    test('organization and package name edits do not change platform metadata',
      () async {
    const root = 'content://mobide/project';
    await _seedFlutterProject(gateway, root);
    await repository.registerRecentProject(
      projectName: 'Old App',
      projectUri: root,
      folderName: 'old_app',
      organization: 'com.example',
      packageName: 'old_app',
    );

    final originalFiles = Map<String, String>.from(gateway.createdFiles);
    final before = (await repository.loadRecentProjects()).single;
    final beforeMetadata = before.technicalMetadata!;

    await repository.updateProjectInfo(
      root,
      displayName: 'My New App',
      organization: 'org.example',
      packageName: 'my_new_app',
    );

    final recent = (await repository.loadRecentProjects()).single;
    expect(recent.displayName, 'My New App');
    expect(recent.folderName, 'old_app');
    expect(recent.organization, 'org.example');
    expect(recent.packageName, 'my_new_app');
    expect(recent.uri, root);
    expect(recent.technicalMetadata?.dartPackageName,
        beforeMetadata.dartPackageName);
    expect(recent.technicalMetadata?.androidNamespace,
        beforeMetadata.androidNamespace);
    expect(recent.technicalMetadata?.androidApplicationId,
        beforeMetadata.androidApplicationId);
    expect(recent.technicalMetadata?.kotlinPackage,
        beforeMetadata.kotlinPackage);
    expect(recent.technicalMetadata?.kotlinSourcePath,
        beforeMetadata.kotlinSourcePath);
    expect(recent.technicalMetadata?.iosBundleIdentifier,
        beforeMetadata.iosBundleIdentifier);
    expect(recent.technicalMetadata?.macosBundleIdentifier,
        beforeMetadata.macosBundleIdentifier);
    expect(recent.technicalMetadata?.linuxApplicationId,
        beforeMetadata.linuxApplicationId);
    expect(gateway.createdFiles, equals(originalFiles));
  });

  test('updates explicitly supplied independent platform identifiers',
      () async {
    const root = 'content://mobide/project/independent_ids';
    await _seedFlutterProject(gateway, root);
    await repository.registerRecentProject(
      projectName: 'Old App',
      projectUri: root,
      folderName: 'old_app',
      organization: 'com.example',
      packageName: 'old_app',
    );

    repository = SafProjectRepository(
      gateway: gateway,
      preferences: preferences,
      metadataUpdater: FlutterProjectMetadataUpdater(gateway: gateway),
    );

    await repository.updateProjectInfo(
      root,
      technicalChanges: const ProjectTechnicalMetadataUpdate(
        dartPackageName: 'new_dart_app',
        androidNamespace: 'net.updated.android.namespace',
        androidApplicationId: 'net.updated.android.application',
        kotlinPackage: 'net.updated.activity',
        iosBundleIdentifier: 'net.updated.ios.application',
        macosBundleIdentifier: 'net.updated.macos.application',
        linuxApplicationId: 'net.updated.linux.application',
      ),
    );

    final recent = (await repository.loadRecentProjects()).single;
    expect(recent.technicalMetadata?.dartPackageName, 'new_dart_app');
    expect(recent.technicalMetadata?.androidNamespace,
        'net.updated.android.namespace');
    expect(recent.technicalMetadata?.androidApplicationId,
        'net.updated.android.application');
    expect(recent.technicalMetadata?.kotlinPackage, 'net.updated.activity');
    expect(recent.technicalMetadata?.kotlinSourcePath,
        'android/app/src/main/kotlin/net/updated/activity/MainActivity.kt');
    expect(recent.technicalMetadata?.iosBundleIdentifier,
        'net.updated.ios.application');
    expect(recent.technicalMetadata?.macosBundleIdentifier,
        'net.updated.macos.application');
    expect(recent.technicalMetadata?.linuxApplicationId,
        'net.updated.linux.application');

    expect(recent.organization, 'com.example');
    expect(recent.packageName, 'old_app');
    expect(gateway.createdFiles['$root/pubspec.yaml'],
        'name: new_dart_app\n');
    expect(gateway.createdFiles['$root/android/app/build.gradle.kts'],
        contains('namespace = "net.updated.android.namespace"'));
    expect(gateway.createdFiles['$root/android/app/build.gradle.kts'],
        contains('applicationId = "net.updated.android.application"'));

    expect(
      gateway.createdFiles.containsKey(
        '$root/android/app/src/main/kotlin/org/fixture/activity/MainActivity.kt',
      ),
      isFalse,
    );
    expect(
      gateway.createdFiles[
        '$root/android/app/src/main/kotlin/net/updated/activity/MainActivity.kt'
      ],
      contains('package net.updated.activity'),
    );

    expect(gateway.createdFiles['$root/ios/Runner.xcodeproj/project.pbxproj'],
        contains('PRODUCT_BUNDLE_IDENTIFIER = net.updated.ios.application;'));
    expect(gateway.createdFiles['$root/macos/Runner.xcodeproj/project.pbxproj'],
        contains('PRODUCT_BUNDLE_IDENTIFIER = net.updated.macos.application;'));
    expect(gateway.createdFiles['$root/macos/Runner/Configs/AppInfo.xcconfig'],
        contains('PRODUCT_BUNDLE_IDENTIFIER = net.updated.macos.application'));
    expect(gateway.createdFiles['$root/linux/CMakeLists.txt'],
        contains('set(APPLICATION_ID "net.updated.linux.application")'));
  });

  test('rolls back technical metadata when recent storage update fails',
      () async {
    const root = 'content://mobide/project/rollback_independent_ids';
    await _seedFlutterProject(gateway, root);
    await repository.registerRecentProject(
      projectName: 'Old App',
      projectUri: root,
      folderName: 'old_app',
      organization: 'com.example',
      packageName: 'old_app',
    );

    repository = SafProjectRepository(
      gateway: gateway,
      preferences: preferences,
      metadataUpdater: FlutterProjectMetadataUpdater(gateway: gateway),
    );

    final originalFiles = Map<String, String>.from(gateway.createdFiles);
    preferences.failWrites = true;

    await expectLater(
      repository.updateProjectInfo(
        root,
        displayName: 'My New App',
        technicalChanges: const ProjectTechnicalMetadataUpdate(
          androidApplicationId: 'net.rollback.application',
          kotlinPackage: 'net.rollback.activity',
        ),
      ),
      throwsStateError,
    );

    expect(gateway.createdFiles, equals(originalFiles));
    expect(
      gateway.createdFiles.containsKey(
        '$root/android/app/src/main/kotlin/org/fixture/activity/MainActivity.kt',
      ),
      isTrue,
    );
    expect(
      gateway.createdFiles.containsKey(
        '$root/android/app/src/main/kotlin/net/rollback/activity/MainActivity.kt',
      ),
      isFalse,
    );

    preferences.failWrites = false;
    final recent = (await repository.loadRecentProjects()).single;
    expect(recent.displayName, 'Old App');
    expect(recent.folderName, 'old_app');
    expect(recent.organization, 'com.example');
    expect(recent.packageName, 'old_app');
  });

test('renaming a project updates its stored URI and preserves metadata and files',
      () async {
    await repository.registerRecentProject(
      projectName: 'Display Name',
      projectUri: 'content://mobide/project',
      folderName: 'MobIDE',
      organization: 'org.example',
      packageName: 'my_app',
    );
    gateway.createdFiles['content://mobide/project/main.dart'] = 'void main() {}';
    gateway.createdBinaryFiles['content://mobide/project/template.zip'] =
        Uint8List.fromList([0, 1, 127, 128, 255]);

    await repository.renameProject('content://mobide/project', 'Renamed');

    final recent = await repository.loadRecentProjects();
    expect(recent.single.displayName, 'Display Name');
    expect(recent.single.folderName, 'Renamed');
    expect(recent.single.organization, 'org.example');
    expect(recent.single.packageName, 'my_app');
    expect(recent.single.uri, 'content://mobide/Renamed');
    expect(
      gateway.createdFiles['content://mobide/Renamed/main.dart'],
      'void main() {}',
    );
    expect(
      gateway.createdBinaryFiles['content://mobide/Renamed/template.zip'],
      [0, 1, 127, 128, 255],
    );

    final renamedBinary = await gateway.stat(
      'content://mobide/Renamed/template.zip',
    );
    expect(renamedBinary?.length, 5);
    expect(renamedBinary?.mimeType, 'application/octet-stream');
  });

  test('rename refuses when persisted SAF access is unavailable', () async {
    await repository.pickAndRememberProject();
    gateway.hasAccess = false;

    await expectLater(
      repository.renameProject('content://mobide/project', 'Renamed'),
      throwsStateError,
    );
    expect(gateway.selectedDirectory?.uri, 'content://mobide/project');
  });

  test('deleting a project removes its files before its root', () async {
    await repository.pickAndRememberProject();
    gateway.createdFiles['content://mobide/project/main.dart'] = 'code';
    gateway.createdFiles['content://mobide/project/lib.dart'] = 'more code';

    await repository.deleteProject('content://mobide/project');

    expect(gateway.createdFiles, isEmpty);
    expect(gateway.deletionOrder, contains('content://mobide/project/main.dart'));
    expect(gateway.deletionOrder.last, 'content://mobide/project');
    expect(await repository.loadRecentProjects(), isEmpty);
  });

  test('reports deletion progress after each successful operation', () async {
    await repository.pickAndRememberProject();
    await gateway.createDirectory('content://mobide/project', 'lib');
    gateway.createdFiles['content://mobide/project/main.dart'] = 'code';
    gateway.createdFiles['content://mobide/project/lib/nested.dart'] = 'nested';

    final progress = <double>[];
    final result = await repository.deleteProject(
      'content://mobide/project',
      onProgress: progress.add,
    );

    expect(result, ProjectDeletionResult.deleted);
    expect(progress, [0, 0.25, 0.5, 0.75, 1]);
    expect(gateway.createdFiles, isEmpty);
    expect(gateway.directories, isEmpty);
  });

  test('reports deleted folder when recent-list storage update fails', () async {
    await repository.pickAndRememberProject();
    gateway.createdFiles['content://mobide/project/main.dart'] = 'code';
    preferences.failWrites = true;

    final result = await repository.deleteProject('content://mobide/project');

    expect(result, ProjectDeletionResult.deletedButRecentCleanupFailed);
    expect(gateway.createdFiles, isEmpty);
    expect(gateway.selectedDirectory, isNull);
    expect(preferences.values, contains('mobide.recent_projects'));
  });

  test('failed recursive deletion keeps the recent project record', () async {
    await repository.pickAndRememberProject();
    gateway.createdFiles['content://mobide/project/main.dart'] = 'code';
    gateway.failDeleteUri = 'content://mobide/project';

    await expectLater(
      repository.deleteProject('content://mobide/project'),
      throwsStateError,
    );

    expect((await repository.loadRecentProjects()).single.uri,
        'content://mobide/project');
  });

  test('extracts Dart and independent Android technical identifiers', () async {
    const root = 'content://mobide/imported';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: imported_app\n',
      'android/app/build.gradle.kts': '''
namespace = "com.example.namespace"
defaultConfig {
  applicationId = "com.example.application"
}
''',
      'android/app/src/main/kotlin/com/example/activity/MainActivity.kt':
          'package com.example.kotlin\n\nclass MainActivity\n',
    });

    final result =
        await FlutterProjectMetadataExtractor(gateway: gateway).extract(root);

    expect(result.metadata.dartPackageName, 'imported_app');
    expect(result.metadata.androidNamespace, 'com.example.namespace');
    expect(result.metadata.androidApplicationId, 'com.example.application');
    expect(result.metadata.kotlinPackage, 'com.example.kotlin');
    expect(
      result.metadata.kotlinSourcePath,
      'android/app/src/main/kotlin/com/example/activity/MainActivity.kt',
    );
    expect(result.isComplete, isTrue);
    expect(result.hasErrors, isFalse);
  });

  test('does not fall back when MainActivity has no valid package', () async {
    const root = 'content://mobide/imported';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: imported_app\n',
      'android/app/build.gradle': '''
namespace "com.example.namespace"
applicationId "com.example.application"
''',
      'android/app/src/main/kotlin/com/example/MainActivity.kt':
          'class MainActivity\n',
      'android/app/src/main/kotlin/com/example/Other.kt':
          'package com.example.other\n\nclass Other\n',
    });

    final result =
        await FlutterProjectMetadataExtractor(gateway: gateway).extract(root);

    expect(result.metadata.kotlinPackage, isNull);
    expect(result.metadata.kotlinSourcePath, isNull);
    expect(result.isComplete, isFalse);
    expect(
      result.issues.any(
        (issue) =>
            issue.code ==
            ProjectMetadataExtractionIssueCode.requiredMetadataMissing,
      ),
      isTrue,
    );
  });

  test('continues extracting other metadata after a file read failure', () async {
    const root = 'content://mobide/imported';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: imported_app\n',
      'android/app/build.gradle.kts': '''
namespace = "com.example.namespace"
applicationId = "com.example.application"
''',
      'android/app/src/main/kotlin/com/example/MainActivity.kt':
          'package com.example.kotlin\n',
    });
    gateway.unreadableFileUris.add(
      '$root/android/app/build.gradle.kts',
    );

    final result =
        await FlutterProjectMetadataExtractor(gateway: gateway).extract(root);

    expect(result.metadata.dartPackageName, 'imported_app');
    expect(result.metadata.kotlinPackage, 'com.example.kotlin');
    expect(result.metadata.androidNamespace, isNull);
    expect(result.hasErrors, isTrue);
    expect(
      result.fileResults.any(
        (file) =>
            file.path == 'android/app/build.gradle.kts' &&
            file.status == ProjectMetadataFileStatus.unreadable,
      ),
      isTrue,
    );
  });

  test('falls back to readable Groovy Gradle when Kotlin DSL is unreadable',
      () async {
    const root = 'content://mobide/gradle_fallback';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: imported_app\n',
      'android/app/build.gradle.kts': 'namespace = \"broken\"',
      'android/app/build.gradle': '''
namespace \"org.sample.namespace\"
applicationId \"org.sample.application\"
''',
      'android/app/src/main/kotlin/org/sample/MainActivity.kt':
          'package org.sample.kotlin\n',
    });
    gateway.unreadableFileUris.add('$root/android/app/build.gradle.kts');

    final result =
        await FlutterProjectMetadataExtractor(gateway: gateway).extract(root);

    expect(result.metadata.androidNamespace, 'org.sample.namespace');
    expect(result.metadata.androidApplicationId, 'org.sample.application');
    expect(result.hasErrors, isTrue);
    expect(
      result.fileResults.any(
        (file) =>
            file.path == 'android/app/build.gradle.kts' &&
            file.status == ProjectMetadataFileStatus.unreadable,
      ),
      isTrue,
    );
  });

  test('ignores the iOS RunnerTests bundle identifier', () async {
    const root = 'content://mobide/ios_test_target';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: imported_app\n',
      'ios/Runner.xcodeproj/project.pbxproj': '''
PRODUCT_BUNDLE_IDENTIFIER = org.sample.application;
PRODUCT_BUNDLE_IDENTIFIER = org.sample.application.RunnerTests;
''',
    });

    final result =
        await FlutterProjectMetadataExtractor(gateway: gateway).extract(root);

    expect(result.metadata.iosBundleIdentifier, 'org.sample.application');
    expect(result.isComplete, isTrue);
  });

  test('reports invalid pubspec content without guessing its name', () async {
    const root = 'content://mobide/imported';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: [invalid\n',
    });

    final result =
        await FlutterProjectMetadataExtractor(gateway: gateway).extract(root);

    expect(result.metadata.dartPackageName, isNull);
    expect(result.isComplete, isFalse);
    expect(result.hasErrors, isTrue);
    expect(
      result.fileResults.single.status,
      ProjectMetadataFileStatus.invalid,
    );
  });

  test('rejects empty and invalid Dart package names in pubspec', () async {
    const invalidNames = ['', 'MyApp', 'my-app', '1app'];

    for (var index = 0; index < invalidNames.length; index++) {
      final root = 'content://mobide/invalid_package_$index';
      await _seedExtractorFiles(gateway, root, {
        'pubspec.yaml': 'name: ${invalidNames[index]}\n',
      });

      final result =
          await FlutterProjectMetadataExtractor(gateway: gateway).extract(root);

      expect(result.metadata.dartPackageName, isNull);
      expect(result.isComplete, isFalse);
      expect(result.hasErrors, isTrue);
      expect(result.fileResults.single.status, ProjectMetadataFileStatus.invalid);
    }
  });

  test('reports missing pubspec for a project without metadata files', () async {
    const root = 'content://mobide/imported';
    await gateway.ensureDirectory(root, ['lib']);

    final result =
        await FlutterProjectMetadataExtractor(gateway: gateway).extract(root);

    expect(result.metadata.dartPackageName, isNull);
    expect(result.isComplete, isFalse);
    expect(result.hasWarnings, isTrue);
    expect(
      result.fileResults.single.status,
      ProjectMetadataFileStatus.missing,
    );
  });

  test('does not infer platform identifiers from other technical identifiers', () async {
    const root = 'content://mobide/imported';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: imported_app\n',
      'android/app/build.gradle.kts': '''
namespace = "org.sample.namespace"
applicationId = "org.sample.application"
''',
      'android/app/src/main/kotlin/org/sample/MainActivity.kt':
          'package org.sample.kotlin\n',
    });

    final result =
        await FlutterProjectMetadataExtractor(gateway: gateway).extract(root);
    expect(result.metadata.androidNamespace, 'org.sample.namespace');
    expect(result.metadata.androidApplicationId, 'org.sample.application');
    expect(result.metadata.kotlinPackage, 'org.sample.kotlin');
  });

  test('reports conflicting Android technical identifiers without guessing', () async {
    const root = 'content://mobide/conflicting_android';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: imported_app\n',
      'android/app/build.gradle.kts': '''
namespace = "org.sample.first"
namespace = "org.sample.second"
applicationId = "org.sample.application"
''',
      'android/app/src/main/kotlin/org/sample/MainActivity.kt':
          'package org.sample.kotlin\n',
    });

    final result =
        await FlutterProjectMetadataExtractor(gateway: gateway).extract(root);

    expect(result.metadata.androidNamespace, isNull);
    expect(result.metadata.androidApplicationId, 'org.sample.application');
    expect(result.isComplete, isFalse);
    expect(
      result.issues.any(
        (issue) =>
            issue.code ==
            ProjectMetadataExtractionIssueCode.conflictingValues,
      ),
      isTrue,
    );
  });

  test('reports conflicting iOS bundle identifiers without guessing', () async {
    const root = 'content://mobide/conflicting_ios';
    await _seedExtractorFiles(gateway, root, {
      'pubspec.yaml': 'name: imported_app\n',
      'ios/Runner.xcodeproj/project.pbxproj': '''
PRODUCT_BUNDLE_IDENTIFIER = org.sample.first;
PRODUCT_BUNDLE_IDENTIFIER = org.sample.second;
''',
    });

    final result =
        await FlutterProjectMetadataExtractor(gateway: gateway).extract(root);

    expect(result.metadata.iosBundleIdentifier, isNull);
    expect(result.isComplete, isFalse);
    expect(
      result.issues.any(
        (issue) =>
            issue.code ==
            ProjectMetadataExtractionIssueCode.conflictingValues,
      ),
      isTrue,
    );
  });

  test('removes a project from recent projects', () async {
    await repository.pickAndRememberProject();

    await repository.removeRecentProject('content://mobide/project');

    expect(await repository.loadRecentProjects(), isEmpty);
  });
}

SafWorkspaceEntry _directory(String name) => SafWorkspaceEntry(
      uri: 'content://mobide/${name.toLowerCase().replaceAll(' ', '_')}',
      name: name,
      isDirectory: true,
      relativePath: '',
    );


Future<void> _seedExtractorFiles(
  _FakeGateway gateway,
  String root,
  Map<String, String> files,
) async {
  for (final entry in files.entries) {
    final segments = entry.key.split('/');
    final parent = await gateway.ensureDirectory(
      root,
      segments.sublist(0, segments.length - 1),
    );
    gateway.createdFiles['$parent/${segments.last}'] = entry.value;
  }
}

Future<void> _seedFlutterProject(
  _FakeGateway gateway,
  String root,
) async {
  const androidNamespace = 'com.fixture.android.namespace';
  const androidApplicationId = 'com.fixture.android.application';
  const kotlinPackage = 'org.fixture.activity';
  const iosBundleIdentifier = 'com.fixture.ios.application';
  const macosBundleIdentifier = 'com.fixture.macos.application';
  const linuxApplicationId = 'com.fixture.linux.application';
  const oldKotlin =
      'android/app/src/main/kotlin/org/fixture/activity/MainActivity.kt';

  final files = <String, String>{
    'pubspec.yaml': 'name: old_app\n',
    'android/app/build.gradle.kts': '''
namespace = "$androidNamespace"
applicationId = "$androidApplicationId"
''',
    'android/app/src/main/AndroidManifest.xml':
        '<manifest><application android:label="Old App" /></manifest>',
    oldKotlin: 'package $kotlinPackage\n\nclass MainActivity\n',
    'ios/Runner/Info.plist': '''
<key>CFBundleName</key>
<string>Old App</string>
''',
    'ios/Runner.xcodeproj/project.pbxproj':
        List.filled(6, 'PRODUCT_BUNDLE_IDENTIFIER = $iosBundleIdentifier;').join('\n'),
    'macos/Runner.xcodeproj/project.pbxproj':
        List.filled(3, 'PRODUCT_BUNDLE_IDENTIFIER = $macosBundleIdentifier;').join('\n'),
    'macos/Runner/Info.plist': '''
<key>CFBundleName</key>
<string>old_app</string>
<key>CFBundleDisplayName</key>
<string>Old App</string>
''',
    '.idea/modules.xml': 'old_app old_app old_app old_app\n',
    'linux/CMakeLists.txt': '''
set(BINARY_NAME "old_app")
set(APPLICATION_ID "$linuxApplicationId")
''',
    'linux/runner/my_application.cc':
        'gtk_window_set_title(window, "Old App");',
    'macos/Runner/Configs/AppInfo.xcconfig': '''
PRODUCT_NAME = old_app
PRODUCT_BUNDLE_IDENTIFIER = $macosBundleIdentifier
PRODUCT_COPYRIGHT = Copyright © 2026 com.example. All rights reserved.
''',
    'macos/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme':
        List.filled(5, 'BuildableName = "old_app.app"').join('\n'),
    'README.md': '# Old App\n',
    'web/index.html': '''
<meta name="apple-mobile-web-app-title" content="Old App">
<title>Old App</title>
''',
    'web/manifest.json':
        '{"name":"Old App","short_name":"Old App","display":"standalone"}',
    'windows/CMakeLists.txt': '''
project(old_app LANGUAGES CXX)
set(BINARY_NAME "old_app")
''',
    'windows/runner/main.cpp': 'window.Create(L"Old App",',
    'windows/runner/Runner.rc': '''
VALUE "CompanyName", "com.example"
VALUE "FileDescription", "Old App"
VALUE "InternalName", "old_app"
VALUE "LegalCopyright", "Copyright (C) 2026 com.example. All rights reserved."
VALUE "OriginalFilename", "old_app.exe"
VALUE "ProductName", "Old App"
''',
  };

  for (final entry in files.entries) {
    final segments = entry.key.split('/');
    final parent = await gateway.ensureDirectory(
      root,
      segments.sublist(0, segments.length - 1),
    );
    gateway.createdFiles['$parent/${segments.last}'] = entry.value;
  }
}

class _FakeGateway implements SafWorkspaceGateway, SafFileManagerGateway {
  SafWorkspaceEntry? selectedDirectory = SafWorkspaceEntry(
    uri: 'content://mobide/project',
    name: 'MobIDE',
    isDirectory: true,
    relativePath: '',
  );
  bool hasAccess = true;

  @override
  Future<SafWorkspaceEntry?> pickDirectory() async => selectedDirectory;

  @override
  Future<bool> hasPersistedAccess(String uri) async => hasAccess;

  @override
  Stream<SafWorkspaceEntry> walk(String rootUri) async* {
    final prefix = '$rootUri/';
    final entries = <SafWorkspaceEntry>[];

    for (final entry in directories.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final relativePath = entry.key.substring(prefix.length);
      entries.add(
        SafWorkspaceEntry(
          uri: entry.key,
          name: relativePath.split('/').last,
          isDirectory: true,
          relativePath: relativePath,
        ),
      );
    }

    for (final entry in createdFiles.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final relativePath = entry.key.substring(prefix.length);
      entries.add(
        SafWorkspaceEntry(
          uri: entry.key,
          name: relativePath.split('/').last,
          isDirectory: false,
          relativePath: relativePath,
          length: entry.value.length,
        ),
      );
    }

    for (final entry in createdBinaryFiles.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final relativePath = entry.key.substring(prefix.length);
      entries.add(
        SafWorkspaceEntry(
          uri: entry.key,
          name: relativePath.split('/').last,
          isDirectory: false,
          relativePath: relativePath,
          length: entry.value.length,
          mimeType: 'application/octet-stream',
        ),
      );
    }

    entries.sort((a, b) => a.relativePath.compareTo(b.relativePath));
    for (final entry in entries) {
      yield entry;
    }
  }

  final Map<String, String> createdFiles = {};
  final Set<String> unreadableFileUris = {};
  final Map<String, Uint8List> createdBinaryFiles = {};

  @override
  Future<SafWorkspaceEntry?> child(
    String rootUri,
    List<String> pathSegments,
  ) async {
    final fileName = pathSegments.join('/');
    final uri = '$rootUri/$fileName';
    final directory = directories[uri];
    if (directory != null) return directory;

    if (!createdFiles.containsKey(uri) &&
        !createdBinaryFiles.containsKey(uri)) {
      return null;
    }

    return SafWorkspaceEntry(
      uri: uri,
      name: pathSegments.last,
      isDirectory: false,
      relativePath: fileName,
      length: createdBinaryFiles[uri]?.length ?? createdFiles[uri]!.length,
    );
  }

  @override
  Future<String> ensureDirectory(
    String rootUri,
    List<String> pathSegments,
  ) async {
    var current = rootUri;
    final traversed = <String>[];

    for (final segment in pathSegments) {
      traversed.add(segment);
      current = '$current/$segment';
      directories.putIfAbsent(
        current,
        () => SafWorkspaceEntry(
          uri: current,
          name: segment,
          isDirectory: true,
          relativePath: traversed.join('/'),
        ),
      );
    }

    return current;
  }

  @override
  Future<String> readText(String fileUri) async {
    if (unreadableFileUris.contains(fileUri)) {
      throw StateError('Simulated text read failure: $fileUri');
    }
    final content = createdFiles[fileUri];
    if (content == null) {
      throw StateError('Text file not found: $fileUri');
    }
    return content;
  }

  @override
  Future<void> writeText(
    String directoryUri,
    String fileName,
    String content,
  ) async {
    final uri = '$directoryUri/$fileName';
    if (!createdFiles.containsKey(uri)) {
      throw StateError('Text file not found: $uri');
    }
    createdFiles[uri] = content;
  }

  @override
  Future<SafWorkspaceEntry> createText(
    String directoryUri,
    String fileName,
    String content,
  ) async {
    final uri = '$directoryUri/$fileName';
    if (createdFiles.containsKey(uri) ||
        createdBinaryFiles.containsKey(uri) ||
        directories.containsKey(uri)) {
      throw StateError('File already exists: $fileName');
    }
    createdFiles[uri] = content;

    return SafWorkspaceEntry(
      uri: uri,
      name: fileName,
      isDirectory: false,
      relativePath: fileName,
    );
  }

  final Map<String, SafWorkspaceEntry> directories = {};
  final List<String> deletionOrder = [];
  String? failDeleteUri;

  @override
  Future<SafWorkspaceEntry?> stat(String uri) async {
    if (selectedDirectory?.uri == uri) return selectedDirectory;

    final directory = directories[uri];
    if (directory != null) return directory;

    if (createdFiles.containsKey(uri)) {
      return SafWorkspaceEntry(
        uri: uri,
        name: uri.split('/').last,
        isDirectory: false,
        relativePath: uri.split('/').last,
      );
    }

    final bytes = createdBinaryFiles[uri];
    if (bytes != null) {
      return SafWorkspaceEntry(
        uri: uri,
        name: uri.split('/').last,
        isDirectory: false,
        relativePath: uri.split('/').last,
        length: bytes.length,
        mimeType: 'application/octet-stream',
      );
    }

    return null;
  }

  @override
  Future<List<SafWorkspaceEntry>> listChildren(String directoryUri) async {
    final prefix = '$directoryUri/';
    final result = <SafWorkspaceEntry>[];
    for (final uri in createdFiles.keys) {
      if (uri.startsWith(prefix) &&
          !uri.substring(prefix.length).contains('/')) {
        final name = uri.substring(prefix.length);
        result.add(SafWorkspaceEntry(
          uri: uri,
          name: name,
          isDirectory: false,
          relativePath: name,
        ));
      }
    }
    for (final entry in createdBinaryFiles.entries) {
      final uri = entry.key;
      if (uri.startsWith(prefix) &&
          !uri.substring(prefix.length).contains('/')) {
        final name = uri.substring(prefix.length);
        result.add(SafWorkspaceEntry(
          uri: uri,
          name: name,
          isDirectory: false,
          relativePath: name,
          length: entry.value.length,
          mimeType: 'application/octet-stream',
        ));
      }
    }
    for (final entry in directories.values) {
      if (entry.uri.startsWith(prefix) &&
          !entry.uri.substring(prefix.length).contains('/')) {
        result.add(entry);
      }
    }
    return result;
  }

  @override
  Future<SafWorkspaceEntry> createDirectory(
    String parentUri,
    String name,
  ) async {
    final uri = '$parentUri/$name';
    if (directories.containsKey(uri) ||
        createdFiles.containsKey(uri) ||
        createdBinaryFiles.containsKey(uri)) {
      throw StateError('An item with this name already exists: $name');
    }
    final entry = SafWorkspaceEntry(
      uri: uri,
      name: name,
      isDirectory: true,
      relativePath: name,
    );
    directories[uri] = entry;
    return entry;
  }

  @override
  Future<SafWorkspaceEntry> createFile(
    String parentUri,
    String name,
    String content,
  ) =>
      createText(parentUri, name, content);

  @override
  Future<SafWorkspaceEntry> createFileBytes(
    String parentUri,
    String name,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) async {
    final uri = '$parentUri/$name';

    if (createdFiles.containsKey(uri) ||
        createdBinaryFiles.containsKey(uri) ||
        directories.containsKey(uri)) {
      throw StateError('File already exists: $name');
    }

    final storedBytes = Uint8List.fromList(bytes);
    createdBinaryFiles[uri] = storedBytes;

    return SafWorkspaceEntry(
      uri: uri,
      name: name,
      isDirectory: false,
      relativePath: name,
      length: storedBytes.length,
      mimeType: mimeType,
    );
  }

  @override
  Future<SafWorkspaceEntry> rename(String uri, String newName) async {
    final oldEntry = await stat(uri);
    if (oldEntry == null) throw StateError('Entry not found.');
    final slash = uri.lastIndexOf('/');
    final newUri = '${uri.substring(0, slash + 1)}$newName';
    if (selectedDirectory?.uri == uri) {
      selectedDirectory = SafWorkspaceEntry(
        uri: newUri,
        name: newName,
        isDirectory: true,
        relativePath: '',
      );
    }
    final fileUpdates = <String, String>{};
    for (final entry in createdFiles.entries.toList()) {
      if (entry.key == uri || entry.key.startsWith('$uri/')) {
        fileUpdates[entry.key] = entry.value;
      }
    }
    for (final key in fileUpdates.keys) {
      createdFiles.remove(key);
      createdFiles['$newUri${key.substring(uri.length)}'] = fileUpdates[key]!;
    }
    final binaryUpdates = <String, Uint8List>{};
    for (final entry in createdBinaryFiles.entries.toList()) {
      if (entry.key == uri || entry.key.startsWith('$uri/')) {
        binaryUpdates[entry.key] = entry.value;
      }
    }
    for (final key in binaryUpdates.keys) {
      createdBinaryFiles.remove(key);
      createdBinaryFiles['$newUri${key.substring(uri.length)}'] =
          binaryUpdates[key]!;
    }
    final unreadableUpdates = unreadableFileUris
        .where((path) => path == uri || path.startsWith('$uri/'))
        .toList();
    for (final path in unreadableUpdates) {
      unreadableFileUris.remove(path);
      unreadableFileUris.add(
        '$newUri${path.substring(uri.length)}',
      );
    }
    directories.remove(uri);
    final renamed = SafWorkspaceEntry(
      uri: newUri,
      name: newName,
      isDirectory: oldEntry.isDirectory,
      relativePath: oldEntry.relativePath,
      length: oldEntry.length,
      mimeType: oldEntry.mimeType,
    );
    if (renamed.isDirectory) directories[newUri] = renamed;
    return renamed;
  }

  @override
  Future<SafWorkspaceEntry> copy(
    String uri,
    String destinationDirectoryUri,
  ) async => throw UnsupportedError('Not used in this test.');

  @override
  Future<SafWorkspaceEntry> move(
    String uri,
    String destinationDirectoryUri,
  ) async => throw UnsupportedError('Not used in this test.');

  @override
  Future<void> delete(String uri) async {
    if (failDeleteUri == uri) throw StateError('Simulated delete failure.');
    deletionOrder.add(uri);

    createdFiles.removeWhere(
      (path, _) => path == uri || path.startsWith('$uri/'),
    );
    unreadableFileUris.removeWhere(
      (path) => path == uri || path.startsWith('$uri/'),
    );
    createdBinaryFiles.removeWhere(
      (path, _) => path == uri || path.startsWith('$uri/'),
    );
    directories.removeWhere(
      (path, _) => path == uri || path.startsWith('$uri/'),
    );

    if (selectedDirectory?.uri == uri) selectedDirectory = null;
  }
}

class _MemoryPreferences implements SafProjectPreferences {
  final Map<String, String> values = {};
  bool failWrites = false;

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> setString(String key, String value) async {
    if (failWrites) throw StateError('Simulated storage failure.');
    values[key] = value;
  }

  @override
  Future<void> removeString(String key) async {
    if (failWrites) throw StateError('Simulated storage failure.');
    values.remove(key);
  }
}
