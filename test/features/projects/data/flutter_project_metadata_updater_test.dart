import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/data/flutter_project_metadata_updater.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';
import 'package:mobide/features/projects/domain/project_technical_metadata.dart';
import 'package:mobide/features/projects/domain/project_technical_metadata_update.dart';

const _root = 'content://mobide/project/old_app';

const _current = ProjectTechnicalMetadata(
  dartPackageName: 'old_app',
  androidNamespace: 'com.mobide.android.namespace',
  androidApplicationId: 'com.mobide.android.application',
  kotlinPackage: 'org.mobide.activity',
  kotlinSourcePath:
      'android/app/src/main/kotlin/org/mobide/activity/BootstrapActivity.kt',
  iosBundleIdentifier: 'com.mobide.ios.application',
  macosBundleIdentifier: 'com.mobide.macos.application',
  linuxApplicationId: 'com.mobide.linux.application',
);

const _oldKotlinPath =
    'android/app/src/main/kotlin/org/mobide/activity/BootstrapActivity.kt';
const _newKotlinPath =
    'android/app/src/main/kotlin/net/newmobide/launcher/BootstrapActivity.kt';

Map<String, String> _projectFiles() {
  return {
    'pubspec.yaml': 'name: old_app\n',
    'android/app/build.gradle.kts': '''
namespace = "com.mobide.android.namespace"
applicationId = "com.mobide.android.application"
''',
    'android/app/src/main/AndroidManifest.xml':
        '<manifest><application android:label="Old App" /></manifest>',
    _oldKotlinPath:
        'package org.mobide.activity\n\nclass BootstrapActivity\n',
    'ios/Runner/Info.plist': '''
<key>CFBundleName</key>
<string>Old App</string>
''',
    'ios/Runner.xcodeproj/project.pbxproj': List.filled(
      6,
      'PRODUCT_BUNDLE_IDENTIFIER = com.mobide.ios.application;',
    ).join('\n'),
    'macos/Runner.xcodeproj/project.pbxproj': List.filled(
      3,
      'PRODUCT_BUNDLE_IDENTIFIER = com.mobide.macos.application;',
    ).join('\n'),
    'macos/Runner/Info.plist': '''
<key>CFBundleName</key>
<string>old_app</string>
<key>CFBundleDisplayName</key>
<string>Old App</string>
''',
    '.idea/modules.xml': 'old_app old_app old_app old_app',
    'linux/CMakeLists.txt': '''
set(BINARY_NAME "old_app")
set(APPLICATION_ID "com.mobide.linux.application")
''',
    'linux/runner/my_application.cc':
        'gtk_window_set_title(window, "Old App");',
    'macos/Runner/Configs/AppInfo.xcconfig': '''
PRODUCT_NAME = old_app
PRODUCT_BUNDLE_IDENTIFIER = com.mobide.macos.application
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
}

void main() {
  late _FakeWorkspaceGateway gateway;
  late FlutterProjectMetadataUpdater updater;

  String file(String path) => gateway.files['$_root/$path']!;

  setUp(() {
    gateway = _FakeWorkspaceGateway();
    for (final entry in _projectFiles().entries) {
      gateway.seedFile(entry.key, entry.value);
    }
    updater = FlutterProjectMetadataUpdater(gateway: gateway);
  });

  test('updates each platform identifier independently', () async {
    final update = await updater.update(
      rootUri: _root,
      current: _current,
      changes: const ProjectTechnicalMetadataUpdate(
        dartPackageName: 'new_dart_app',
        androidNamespace: 'net.newmobide.android.namespace',
        androidApplicationId: 'net.newmobide.android.application',
        kotlinPackage: 'net.newmobide.launcher',
        iosBundleIdentifier: 'net.newmobide.ios.application',
        macosBundleIdentifier: 'net.newmobide.macos.application',
        linuxApplicationId: 'net.newmobide.linux.application',
      ),
    );

    expect(file('pubspec.yaml'), 'name: new_dart_app\n');
    expect(
      file('android/app/build.gradle.kts'),
      contains('namespace = "net.newmobide.android.namespace"'),
    );
    expect(
      file('android/app/build.gradle.kts'),
      contains('applicationId = "net.newmobide.android.application"'),
    );
    expect(file(_newKotlinPath),
        'package net.newmobide.launcher\n\nclass BootstrapActivity\n');
    expect(gateway.files.containsKey('$_root/$_oldKotlinPath'), isFalse);
    expect(update.kotlinSourcePath, _newKotlinPath);

    expect(
      file('ios/Runner.xcodeproj/project.pbxproj'),
      isNot(contains(_current.iosBundleIdentifier!)),
    );
    expect(
      file('ios/Runner.xcodeproj/project.pbxproj'),
      contains('PRODUCT_BUNDLE_IDENTIFIER = net.newmobide.ios.application;'),
    );
    expect(
      file('macos/Runner.xcodeproj/project.pbxproj'),
      contains('PRODUCT_BUNDLE_IDENTIFIER = net.newmobide.macos.application;'),
    );
    expect(
      file('macos/Runner/Configs/AppInfo.xcconfig'),
      contains('PRODUCT_BUNDLE_IDENTIFIER = net.newmobide.macos.application'),
    );
    expect(
      file('linux/CMakeLists.txt'),
      contains('set(APPLICATION_ID "net.newmobide.linux.application")'),
    );
  });

  test('changes only explicitly supplied technical fields', () async {
    final originalIos = file('ios/Runner.xcodeproj/project.pbxproj');
    final originalMacos = file('macos/Runner.xcodeproj/project.pbxproj');
    final originalLinux = file('linux/CMakeLists.txt');
    final originalPubspec = file('pubspec.yaml');
    final originalKotlin = file(_oldKotlinPath);

    await updater.update(
      rootUri: _root,
      current: _current,
      changes: const ProjectTechnicalMetadataUpdate(
        androidApplicationId: 'net.only.application',
      ),
    );

    expect(
      file('android/app/build.gradle.kts'),
      contains('namespace = "${_current.androidNamespace}"'),
    );
    expect(
      file('android/app/build.gradle.kts'),
      contains('applicationId = "net.only.application"'),
    );
    expect(file('pubspec.yaml'), originalPubspec);
    expect(file(_oldKotlinPath), originalKotlin);
    expect(file('ios/Runner.xcodeproj/project.pbxproj'), originalIos);
    expect(file('macos/Runner.xcodeproj/project.pbxproj'), originalMacos);
    expect(file('linux/CMakeLists.txt'), originalLinux);
  });

  test('does not infer platform identifiers from organization or package name',
      () async {
    final originalFiles = Map<String, String>.from(gateway.files);

    final update = await updater.update(
      rootUri: _root,
      current: _current,
      changes: const ProjectTechnicalMetadataUpdate(),
    );

    expect(gateway.files, originalFiles);
    expect(update.kotlinSourcePath, _oldKotlinPath);
    expect(gateway.writeCalls, 0);
    expect(gateway.createCalls, 0);
    expect(gateway.deleteCalls, 0);
  });

  test('rejects invalid explicit values before writing any file', () async {
    final originalFiles = Map<String, String>.from(gateway.files);

    expect(
      () => updater.update(
        rootUri: _root,
        current: _current,
        changes: const ProjectTechnicalMetadataUpdate(
          androidApplicationId: '',
        ),
      ),
      throwsArgumentError,
    );

    expect(gateway.files, originalFiles);
    expect(gateway.writeCalls, 0);
    expect(gateway.createCalls, 0);
  });

  test('does not fall back when the selected Kotlin Gradle file is unreadable',
      () async {
    gateway.seedFile(
      'android/app/build.gradle',
      'namespace = "com.mobide.android.namespace"\n'
          'applicationId = "com.mobide.android.application"\n',
    );
    gateway.unreadableFileUris.add('$_root/android/app/build.gradle.kts');
    final originalFiles = Map<String, String>.from(gateway.files);

    await expectLater(
      updater.update(
        rootUri: _root,
        current: _current,
        changes: const ProjectTechnicalMetadataUpdate(
          androidNamespace: 'net.newmobide.namespace',
        ),
      ),
      throwsStateError,
    );

    expect(gateway.files, originalFiles);
    expect(gateway.writeCalls, 0);
    expect(gateway.createCalls, 0);
  });

  test('refuses Kotlin package changes without a trusted source path',
      () async {
    final originalFiles = Map<String, String>.from(gateway.files);
    const currentWithoutPath = ProjectTechnicalMetadata(
      kotlinPackage: 'org.mobide.activity',
    );

    await expectLater(
      updater.update(
        rootUri: _root,
        current: currentWithoutPath,
        changes: const ProjectTechnicalMetadataUpdate(
          kotlinPackage: 'net.newmobide.launcher',
        ),
      ),
      throwsStateError,
    );

    expect(gateway.files, originalFiles);
    expect(gateway.writeCalls, 0);
    expect(gateway.createCalls, 0);
  });

  test('preserves all original files when a later write fails', () async {
    final originalFiles = Map<String, String>.from(gateway.files);
    gateway.failWriteAtCall = 2;

    await expectLater(
      updater.update(
        rootUri: _root,
        current: _current,
        changes: const ProjectTechnicalMetadataUpdate(
          dartPackageName: 'new_dart_app',
          androidApplicationId: 'net.newmobide.application',
          iosBundleIdentifier: 'net.newmobide.ios.application',
        ),
      ),
      throwsStateError,
    );

    expect(gateway.files, originalFiles);
    expect(gateway.files.containsKey('$_root/$_newKotlinPath'), isFalse);
  });

  test('removes a partially created Kotlin file and restores written files',
      () async {
    final originalFiles = Map<String, String>.from(gateway.files);
    gateway.failCreateAfterWriting = true;

    await expectLater(
      updater.update(
        rootUri: _root,
        current: _current,
        changes: const ProjectTechnicalMetadataUpdate(
          androidApplicationId: 'net.newmobide.application',
          kotlinPackage: 'net.newmobide.launcher',
        ),
      ),
      throwsA(isA<SafGatewayRecoveryException>()),
    );

    expect(gateway.files, originalFiles);
    expect(gateway.files.containsKey('$_root/$_newKotlinPath'), isFalse);
  });

  test('removes the new Kotlin file and restores changes when old deletion fails',
      () async {
    final originalFiles = Map<String, String>.from(gateway.files);
    gateway.failDeleteUri = '$_root/$_oldKotlinPath';

    await expectLater(
      updater.update(
        rootUri: _root,
        current: _current,
        changes: const ProjectTechnicalMetadataUpdate(
          androidApplicationId: 'net.newmobide.application',
          kotlinPackage: 'net.newmobide.launcher',
        ),
      ),
      throwsStateError,
    );

    expect(gateway.files, originalFiles);
    expect(gateway.files.containsKey('$_root/$_newKotlinPath'), isFalse);
  });
}

class _FakeWorkspaceGateway implements SafWorkspaceGateway, SafFileManagerGateway {
  final Map<String, String> files = {};
  final Map<String, SafWorkspaceEntry> directories = {};
  final Set<String> unreadableFileUris = {};

  int writeCalls = 0;
  int createCalls = 0;
  int deleteCalls = 0;

  int? failWriteAtCall;
  bool failCreateAfterWriting = false;
  String? failDeleteUri;

  _FakeWorkspaceGateway() {
    directories[_root] = _entry(
      _root,
      isDirectory: true,
    );
  }

  String _uri(String parent, String name) => '$parent/$name';

  SafWorkspaceEntry _entry(
    String uri, {
    required bool isDirectory,
  }) {
    return SafWorkspaceEntry(
      uri: uri,
      name: uri.split('/').last,
      isDirectory: isDirectory,
      relativePath: uri,
    );
  }

  void seedFile(String path, String content) {
    final segments = path.split('/');
    var parent = _root;

    for (final segment in segments.take(segments.length - 1)) {
      parent = _uri(parent, segment);
      directories.putIfAbsent(
        parent,
        () => _entry(parent, isDirectory: true),
      );
    }

    files[_uri(parent, segments.last)] = content;
  }

  @override
  Future<SafWorkspaceEntry?> pickDirectory() async => null;

  @override
  Future<bool> hasPersistedAccess(String uri) async => true;

  @override
  Stream<SafWorkspaceEntry> walk(String rootUri) async* {}

  @override
  Future<SafWorkspaceEntry?> child(
    String rootUri,
    List<String> pathSegments,
  ) async {
    final uri = pathSegments.fold(
      rootUri,
      _uri,
    );

    final directory = directories[uri];
    if (directory != null) return directory;

    if (!files.containsKey(uri)) return null;

    return _entry(uri, isDirectory: false);
  }

  @override
  Future<String> ensureDirectory(
    String rootUri,
    List<String> pathSegments,
  ) async {
    var current = rootUri;

    for (final segment in pathSegments) {
      current = _uri(current, segment);
      directories.putIfAbsent(
        current,
        () => _entry(current, isDirectory: true),
      );
    }

    return current;
  }

  @override
  Future<String> readText(String fileUri) async {
    if (unreadableFileUris.contains(fileUri)) {
      throw StateError('File is unreadable: $fileUri');
    }
    final content = files[fileUri];
    if (content == null) {
      throw StateError('File not found: $fileUri');
    }
    return content;
  }

  @override
  Future<void> writeText(
    String directoryUri,
    String fileName,
    String content,
  ) async {
    writeCalls++;
    if (writeCalls == failWriteAtCall) {
      throw StateError('Injected write failure.');
    }

    final uri = _uri(directoryUri, fileName);

    if (!files.containsKey(uri)) {
      throw StateError('File not found: $uri');
    }

    files[uri] = content;
  }

  @override
  Future<SafWorkspaceEntry> createText(
    String directoryUri,
    String fileName,
    String content,
  ) async {
    createCalls++;
    final uri = _uri(directoryUri, fileName);

    if (files.containsKey(uri) || directories.containsKey(uri)) {
      throw StateError('Entry already exists: $uri');
    }

    files[uri] = content;
    if (failCreateAfterWriting) {
      final error = StateError('Injected create failure after writing.');
      throw SafGatewayRecoveryException(
        operation: 'createText',
        recoveryUri: uri,
        operationError: error,
        recoveryError: error,
      );
    }

    return _entry(uri, isDirectory: false);
  }

  @override
  Future<List<SafWorkspaceEntry>> listChildren(String directoryUri) async {
    if (!directories.containsKey(directoryUri)) {
      throw StateError('Directory not found: $directoryUri');
    }

    final prefix = '$directoryUri/';
    final result = <SafWorkspaceEntry>[];

    for (final uri in directories.keys) {
      if (uri.startsWith(prefix) &&
          !uri.substring(prefix.length).contains('/')) {
        result.add(directories[uri]!);
      }
    }

    for (final uri in files.keys) {
      if (uri.startsWith(prefix) &&
          !uri.substring(prefix.length).contains('/')) {
        result.add(_entry(uri, isDirectory: false));
      }
    }

    return result;
  }

  @override
  Future<SafWorkspaceEntry?> stat(String uri) async {
    return directories[uri] ??
        (files.containsKey(uri) ? _entry(uri, isDirectory: false) : null);
  }

  @override
  Future<SafWorkspaceEntry> createDirectory(
    String parentUri,
    String name,
  ) async {
    final uri = _uri(parentUri, name);
    if (directories.containsKey(uri) || files.containsKey(uri)) {
      throw StateError('Entry already exists: $uri');
    }

    final entry = _entry(uri, isDirectory: true);
    directories[uri] = entry;
    return entry;
  }

  @override
  Future<SafWorkspaceEntry> createFile(
    String parentUri,
    String name,
    String content,
  ) => createText(parentUri, name, content);

  @override
  Future<SafWorkspaceEntry> createFileBytes(
    String parentUri,
    String name,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) async => throw UnsupportedError('Not used in this test.');

  @override
  Future<SafWorkspaceEntry> rename(String uri, String newName) async =>
      throw UnsupportedError('Not used in this test.');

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
    deleteCalls++;

    if (uri == failDeleteUri) {
      throw StateError('Injected delete failure.');
    }

    if (directories.containsKey(uri)) {
      if ((await listChildren(uri)).isNotEmpty) {
        throw StateError('Directory is not empty: $uri');
      }
      directories.remove(uri);
      return;
    }

    if (!files.containsKey(uri)) {
      throw StateError('Entry not found: $uri');
    }
    files.remove(uri);
  }
}
