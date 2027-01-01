import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/data/flutter_project_metadata_updater.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';
import 'package:mobide/features/projects/domain/flutter_project_installation.dart';

const _root = 'content://mobide/project/old_app';

const _current = ProjectMetadata(
  displayName: 'Old App',
  directoryName: 'old_app',
  packageName: 'old_app',
  organization: 'com.example',
  dartPackageName: 'old_app',
);

const _next = ProjectMetadata(
  displayName: 'My New App',
  directoryName: 'old_app',
  packageName: 'my_new_app',
  organization: 'org.example',
  dartPackageName: 'my_dart_app',
);

const _oldKotlinPath =
    'android/app/src/main/kotlin/com/example/old_app/MainActivity.kt';

const _newKotlinPath =
    'android/app/src/main/kotlin/org/example/my_new_app/MainActivity.kt';

Map<String, String> _projectFiles() {
  const oldId = 'com.example.old_app';

  return {
    'pubspec.yaml': 'name: old_app\n',
    'android/app/build.gradle.kts': '''
namespace = "$oldId"
applicationId = "$oldId"
''',
    'android/app/src/main/AndroidManifest.xml':
        '<manifest><application android:label="Old App" /></manifest>',
    _oldKotlinPath: 'package $oldId\n\nclass MainActivity\n',
    'ios/Runner/Info.plist': '''
<key>CFBundleName</key>
<string>Old App</string>
''',
    'ios/Runner.xcodeproj/project.pbxproj':
        List.filled(
          6,
          'PRODUCT_BUNDLE_IDENTIFIER = $oldId;',
        ).join('\n'),
    'macos/Runner.xcodeproj/project.pbxproj':
        List.filled(
          3,
          'PRODUCT_BUNDLE_IDENTIFIER = $oldId;',
        ).join('\n'),
    'macos/Runner/Info.plist': '''
<key>CFBundleName</key>
<string>old_app</string>
<key>CFBundleDisplayName</key>
<string>Old App</string>
''',
    '.idea/modules.xml': '''
old_app old_app old_app old_app
''',
    'linux/CMakeLists.txt': '''
set(BINARY_NAME "old_app")
set(APPLICATION_ID "$oldId")
''',
    'linux/runner/my_application.cc':
        'gtk_window_set_title(window, "Old App");',
    'macos/Runner/Configs/AppInfo.xcconfig': '''
PRODUCT_NAME = old_app
PRODUCT_BUNDLE_IDENTIFIER = $oldId
PRODUCT_COPYRIGHT = Copyright © 2026 com.example. All rights reserved.
''',
    'macos/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme':
        List.filled(
          5,
          'BuildableName = "old_app.app"',
        ).join('\n'),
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
    'windows/runner/main.cpp':
        'window.Create(L"Old App",',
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

  setUp(() {
    gateway = _FakeWorkspaceGateway();
    for (final entry in _projectFiles().entries) {
      gateway.seedFile(entry.key, entry.value);
    }

    updater = FlutterProjectMetadataUpdater(gateway: gateway);
  });

  test('does not change pubspec when only platform package changes', () async {
    const platformOnly = ProjectMetadata(
      displayName: 'Old App',
      directoryName: 'old_app',
      packageName: 'new_platform_name',
      organization: 'com.example',
      dartPackageName: 'old_app',
    );

    await updater.update(
      rootUri: _root,
      current: _current,
      next: platformOnly,
    );

    expect(gateway.files['$_root/pubspec.yaml'], 'name: old_app\n');
  });

  test('preserves pubspec when existing Dart package name is unknown', () async {
    const unknownCurrent = ProjectMetadata(
      displayName: 'Old App',
      directoryName: 'old_app',
      packageName: 'old_app',
      organization: 'com.example',
    );

    await updater.update(
      rootUri: _root,
      current: unknownCurrent,
      next: _next,
    );

    expect(gateway.files['$_root/pubspec.yaml'], 'name: old_app\n');
  });

  test('updates project metadata and moves Kotlin source', () async {
    final originalFiles = Map<String, String>.from(gateway.files);

    final update = await updater.update(
      rootUri: _root,
      current: _current,
      next: _next,
    );

    expect(gateway.files['$_root/pubspec.yaml'], 'name: my_dart_app\n');
    expect(
      gateway.files['$_root/android/app/build.gradle.kts'],
      contains('namespace = "org.example.my_new_app"'),
    );
    expect(
      gateway.files['$_root/android/app/build.gradle.kts'],
      contains('applicationId = "org.example.my_new_app"'),
    );
    expect(
      gateway.files['$_root/android/app/src/main/AndroidManifest.xml'],
      contains('android:label="My New App"'),
    );

    expect(gateway.files.containsKey('$_root/$_oldKotlinPath'), isFalse);
    expect(
      gateway.files['$_root/$_newKotlinPath'],
      contains('package org.example.my_new_app'),
    );

    expect(
      gateway.files['$_root/ios/Runner/Info.plist'],
      contains('<string>My New App</string>'),
    );
    expect(
      gateway.files['$_root/macos/Runner/Info.plist'],
      contains('<key>CFBundleName</key>\n<string>old_app</string>'),
    );
    expect(
      gateway.files['$_root/macos/Runner/Info.plist'],
      contains('<key>CFBundleDisplayName</key>\n<string>My New App</string>'),
    );
    expect(
      gateway.files['$_root/.idea/modules.xml'],
      contains('my_new_app'),
    );
    expect(
      gateway.files['$_root/web/manifest.json'],
      contains('"name": "My New App"'),
    );
    expect(
      gateway.files['$_root/windows/runner/Runner.rc'],
      contains('"Copyright (C) 2026 org.example.'),
    );

    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org',
      ),
      isTrue,
    );
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org/example',
      ),
      isTrue,
    );
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org/example/my_new_app',
      ),
      isTrue,
    );

    await update.rollback();

    expect(gateway.files, equals(originalFiles));
    expect(gateway.files.containsKey('$_root/$_newKotlinPath'), isFalse);
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org',
      ),
      isFalse,
    );
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org/example',
      ),
      isFalse,
    );
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org/example/my_new_app',
      ),
      isFalse,
    );
    expect(
      gateway.files['$_root/$_oldKotlinPath'],
      originalFiles['$_root/$_oldKotlinPath'],
    );
  });

  test('does not write anything when a required file is missing', () async {
    gateway.files.remove('$_root/windows/runner/Runner.rc');

    await expectLater(
      updater.update(
        rootUri: _root,
        current: _current,
        next: _next,
      ),
      throwsStateError,
    );

    expect(gateway.writeCalls, 0);
    expect(gateway.createCalls, 0);
    expect(gateway.deleteCalls, 0);
  });

  test('rejects folder-name changes through metadata update', () async {
    const invalidNext = ProjectMetadata(
      displayName: 'My New App',
      directoryName: 'renamed_folder',
      packageName: 'my_new_app',
      organization: 'org.example',
    );

    await expectLater(
      updater.update(
        rootUri: _root,
        current: _current,
        next: invalidNext,
      ),
      throwsArgumentError,
    );

    expect(gateway.writeCalls, 0);
    expect(gateway.createCalls, 0);
    expect(gateway.deleteCalls, 0);
  });

  test('restores previously written files when a later write fails', () async {
    final originalFiles = Map<String, String>.from(gateway.files);
    gateway.failWriteAtCall = 2;

    await expectLater(
      updater.update(
        rootUri: _root,
        current: _current,
        next: _next,
      ),
      throwsStateError,
    );

    expect(gateway.files, equals(originalFiles));
    expect(gateway.files.containsKey('$_root/$_newKotlinPath'), isFalse);
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org',
      ),
      isFalse,
    );
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org/example',
      ),
      isFalse,
    );
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org/example/my_new_app',
      ),
      isFalse,
    );
  });

  test('cleans up a partially created Kotlin file when creation fails', () async {
    final originalFiles = Map<String, String>.from(gateway.files);
    gateway.failCreateAfterWriting = true;

    await expectLater(
      updater.update(
        rootUri: _root,
        current: _current,
        next: _next,
      ),
      throwsStateError,
    );

    expect(gateway.files, equals(originalFiles));
    expect(gateway.files.containsKey('$_root/$_newKotlinPath'), isFalse);
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org',
      ),
      isFalse,
    );
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org/example',
      ),
      isFalse,
    );
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org/example/my_new_app',
      ),
      isFalse,
    );
  });

  test('removes the new Kotlin file and restores changes when old-file deletion fails', () async {
    final originalFiles = Map<String, String>.from(gateway.files);
    gateway.failDeleteUri = '$_root/$_oldKotlinPath';

    await expectLater(
      updater.update(
        rootUri: _root,
        current: _current,
        next: _next,
      ),
      throwsStateError,
    );

    expect(gateway.files, equals(originalFiles));
    expect(gateway.files.containsKey('$_root/$_newKotlinPath'), isFalse);
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org',
      ),
      isFalse,
    );
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org/example',
      ),
      isFalse,
    );
    expect(
      gateway.directories.containsKey(
        '$_root/android/app/src/main/kotlin/org/example/my_new_app',
      ),
      isFalse,
    );
  });
}

class _FakeWorkspaceGateway implements SafWorkspaceGateway, SafFileManagerGateway {
  final Map<String, String> files = {};
  final Map<String, SafWorkspaceEntry> directories = {};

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
      throw StateError('Injected create failure after writing.');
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
