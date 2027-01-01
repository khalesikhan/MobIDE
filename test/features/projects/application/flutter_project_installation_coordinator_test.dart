import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:mobide/features/projects/application/flutter_project_installation_coordinator.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';
import 'package:mobide/features/projects/domain/flutter_project_installation.dart';
import 'package:mobide/features/projects/domain/flutter_template_validator.dart';
import 'package:mobide/features/projects/domain/template_extraction.dart';

const _rootUri = 'content://tree/root';

const _requiredDirectories = <String>[
  'android',
  'ios',
  'web',
  'windows',
  'linux',
  'macos',
];

const _requiredFiles = <String>[
  'pubspec.yaml',
  '.metadata',
  'analysis_options.yaml',
  'lib/main.dart',
  'android/app/src/main/AndroidManifest.xml',
  'android/gradlew',
  'android/gradle/wrapper/gradle-wrapper.jar',
  'ios/Runner.xcodeproj/project.pbxproj',
  'web/index.html',
  'windows/CMakeLists.txt',
  'windows/runner/main.cpp',
  'linux/CMakeLists.txt',
  'linux/runner/main.cc',
  'macos/Runner.xcodeproj/project.pbxproj',
  'macos/Runner/Info.plist',
];

ProjectMetadata _metadata({
  String displayName = 'My App',
  String directoryName = 'my_app',
  String packageName = 'my_app',
  String organization = 'com.example',
  String? dartPackageName = 'my_app',
}) {
  return ProjectMetadata(
    displayName: displayName,
    directoryName: directoryName,
    packageName: packageName,
    organization: organization,
    dartPackageName: dartPackageName,
  );
}

void main() {
  group('FlutterProjectInstallationCoordinator', () {
    test('extracts, verifies and registers the completed project', () async {
      final fileManager = _FakeFileManagerGateway();
      final workspace = _FakeWorkspaceGateway(fileManager);
      var registered = false;
      final progress = <double>[];

      final coordinator = _coordinator(
        fileManager: fileManager,
        workspace: workspace,
        registerRecentProject: ({
          required projectName,
          required projectUri,
          required folderName,
          required organization,
          required packageName,
        }) async {
          expect(projectName, 'My App');
          expect(folderName, 'my_app');
          expect(organization, 'com.example');
          expect(packageName, 'my_app');
          expect(fileManager.hasPath(projectUri, 'lib/main.dart'), isTrue);
          registered = true;
        },
      );

      final result = await coordinator.install(
        _metadata(),
        destinationDirectoryUri: _rootUri,
        onProgress: progress.add,
      );

      expect(result.isSuccess, isTrue);
      expect(result.error, isNull);
      expect(result.projectName, 'My App');
      expect(result.projectUri, '$_rootUri/my_app');
      expect(result.mediaScanProtectionWarning, isFalse);
      expect(fileManager.hasPath(result.projectUri!, '.nomedia'), isTrue);
      expect(registered, isTrue);
      expect(progress, contains(0.65));
      expect(progress, contains(0.85));
      expect(progress.last, 1);
    });

    test('continues project creation when .nomedia creation fails', () async {
      final fileManager = _FakeFileManagerGateway()
        ..failCreateFileBytes = true;
      final workspace = _FakeWorkspaceGateway(fileManager);
      final coordinator = _coordinator(
        fileManager: fileManager,
        workspace: workspace,
      );

      final result = await coordinator.install(
        _metadata(),
        destinationDirectoryUri: _rootUri,
      );

      expect(result.isSuccess, isTrue);
      expect(result.error, isNull);
      expect(result.mediaScanProtectionWarning, isTrue);
      expect(result.projectUri, '$_rootUri/my_app');
      expect(fileManager.hasPath(result.projectUri!, 'lib/main.dart'), isTrue);
      expect(fileManager.hasPath(result.projectUri!, '.nomedia'), isFalse);
    });

    test('rejects invalid metadata before loading the template', () async {
      final fileManager = _FakeFileManagerGateway();
      final workspace = _FakeWorkspaceGateway(fileManager);
      final source = _FakeTemplateSource();

      final coordinator = _coordinator(
        fileManager: fileManager,
        workspace: workspace,
        source: source,
      );

      final result = await coordinator.install(
        _metadata(directoryName: '../invalid'),
        destinationDirectoryUri: _rootUri,
      );

      expect(result.isSuccess, isFalse);
      expect(result.error, ProjectInstallError.invalidMetadata);
      expect(source.loadCount, 0);
      expect(fileManager.createdDirectories, isEmpty);
    });

    test('rejects missing Dart package metadata before loading the template',
        () async {
      final fileManager = _FakeFileManagerGateway();
      final workspace = _FakeWorkspaceGateway(fileManager);
      final source = _FakeTemplateSource();

      final coordinator = _coordinator(
        fileManager: fileManager,
        workspace: workspace,
        source: source,
      );

      final result = await coordinator.install(
        _metadata(dartPackageName: null),
        destinationDirectoryUri: _rootUri,
      );

      expect(result.isSuccess, isFalse);
      expect(result.error, ProjectInstallError.invalidMetadata);
      expect(source.loadCount, 0);
      expect(fileManager.createdDirectories, isEmpty);
    });

    test('rejects invalid Dart package metadata before loading the template',
        () async {
      final fileManager = _FakeFileManagerGateway();
      final workspace = _FakeWorkspaceGateway(fileManager);
      final source = _FakeTemplateSource();

      final coordinator = _coordinator(
        fileManager: fileManager,
        workspace: workspace,
        source: source,
      );

      final result = await coordinator.install(
        _metadata(dartPackageName: 'Invalid-Name'),
        destinationDirectoryUri: _rootUri,
      );

      expect(result.isSuccess, isFalse);
      expect(result.error, ProjectInstallError.invalidMetadata);
      expect(source.loadCount, 0);
      expect(fileManager.createdDirectories, isEmpty);
    });

    test('rejects an existing project directory', () async {
      final fileManager = _FakeFileManagerGateway();
      fileManager.addDirectoryPath(_rootUri, 'my_app');

      final workspace = _FakeWorkspaceGateway(fileManager);
      final source = _FakeTemplateSource();

      final coordinator = _coordinator(
        fileManager: fileManager,
        workspace: workspace,
        source: source,
      );

      final result = await coordinator.install(
        _metadata(),
        destinationDirectoryUri: _rootUri,
      );

      expect(result.isSuccess, isFalse);
      expect(result.error, ProjectInstallError.destinationConflict);
      expect(source.loadCount, 0);
      expect(fileManager.createdDirectories, isEmpty);
    });

    test('cleans up the project when recent registration fails', () async {
      final fileManager = _FakeFileManagerGateway();
      final workspace = _FakeWorkspaceGateway(fileManager);
      final coordinator = _coordinator(
        fileManager: fileManager,
        workspace: workspace,
        registerRecentProject: ({
          required projectName,
          required projectUri,
          required folderName,
          required organization,
          required packageName,
        }) async {
          throw StateError('Simulated recent registration failure');
        },
      );

      final result = await coordinator.install(
        _metadata(),
        destinationDirectoryUri: _rootUri,
      );

      expect(result.isSuccess, isFalse);
      expect(result.error, ProjectInstallError.recentRegistrationFailed);
      expect(result.recoveryError, isNull);
      expect(await fileManager.stat('$_rootUri/my_app'), isNull);
    });

    test('preserves the recovery error when project cleanup fails', () async {
      final fileManager = _FakeFileManagerGateway()..failDelete = true;
      final workspace = _FakeWorkspaceGateway(fileManager);
      final coordinator = _coordinator(
        fileManager: fileManager,
        workspace: workspace,
        extractor: _FakeTemplateExtractor(
          fileManager,
          shouldFail: true,
        ),
      );

      final result = await coordinator.install(
        _metadata(),
        destinationDirectoryUri: _rootUri,
      );

      expect(result.isSuccess, isFalse);
      expect(result.error, ProjectInstallError.storageFailure);
      expect(result.recoveryError, isNotNull);
      expect(result.recoveryError.toString(),
          contains('Simulated extraction failure'));
      expect(result.recoveryError.toString(),
          contains('Simulated cleanup failure'));
      expect(await fileManager.stat('$_rootUri/my_app'), isNotNull);
    });

    test('cleans up the root when root directory creation needs recovery',
        () async {
      final fileManager = _FakeFileManagerGateway()
        ..failRootCreateAfterCreate = true;
      final workspace = _FakeWorkspaceGateway(fileManager);
      final coordinator = _coordinator(
        fileManager: fileManager,
        workspace: workspace,
      );

      final result = await coordinator.install(
        _metadata(),
        destinationDirectoryUri: _rootUri,
      );

      expect(result.isSuccess, isFalse);
      expect(result.error, ProjectInstallError.storageFailure);
      expect(result.recoveryError, isNull);
      expect(await fileManager.stat('$_rootUri/my_app'), isNull);
    });

    test('removes an incomplete project when extraction fails', () async {
      final fileManager = _FakeFileManagerGateway();
      final workspace = _FakeWorkspaceGateway(fileManager);

      final coordinator = _coordinator(
        fileManager: fileManager,
        workspace: workspace,
        extractor: _FakeTemplateExtractor(
          fileManager,
          shouldFail: true,
        ),
      );

      final result = await coordinator.install(
        _metadata(),
        destinationDirectoryUri: _rootUri,
      );

      expect(result.isSuccess, isFalse);
      expect(result.error, ProjectInstallError.storageFailure);
      expect(result.recoveryError, isNull);
      expect(await fileManager.stat('$_rootUri/my_app'), isNull);
    });
  });
}

FlutterProjectInstallationCoordinator _coordinator({
  required _FakeFileManagerGateway fileManager,
  required _FakeWorkspaceGateway workspace,
  _FakeTemplateSource? source,
  TemplateExtractor? extractor,
  ProjectRecentRegistrar? registerRecentProject,
}) {
  return FlutterProjectInstallationCoordinator(
    templateSource: source ?? _FakeTemplateSource(),
    templateValidator: _FakeTemplateValidator(),
    extractor: extractor ?? _FakeTemplateExtractor(fileManager),
    workspaceGateway: workspace,
    fileManagerGateway: fileManager,
    registerRecentProject: registerRecentProject ??
        ({
          required projectName,
          required projectUri,
          required folderName,
          required organization,
          required packageName,
        }) async {},
  );
}

class _FakeTemplateSource implements FlutterTemplateSource {
  int loadCount = 0;

  @override
  Future<Uint8List> loadTemplate() async {
    loadCount++;
    return Uint8List.fromList([1, 2, 3]);
  }
}

class _FakeTemplateValidator implements FlutterTemplateValidator {
  @override
  FlutterTemplateValidationResult validate(List<int> archiveBytes) {
    return FlutterTemplateValidationResult.valid(
      template: ValidatedTemplateArchive(entries: const []),
    );
  }
}

class _FakeTemplateExtractor implements TemplateExtractor {
  _FakeTemplateExtractor(
    this.fileManager, {
    this.shouldFail = false,
  });

  final _FakeFileManagerGateway fileManager;
  final bool shouldFail;

  @override
  Future<void> extract(
    ValidatedTemplateArchive template, {
    required String destinationDirectoryUri,
    required ProjectMetadata metadata,
    void Function(double progress)? onProgress,
  }) async {
    if (shouldFail) {
      fileManager.addFilePath(destinationDirectoryUri, 'partial.txt');
      throw StateError('Simulated extraction failure');
    }

    for (final path in _requiredDirectories) {
      fileManager.addDirectoryPath(destinationDirectoryUri, path);
    }
    onProgress?.call(0.5);

    for (final path in _requiredFiles) {
      fileManager.addFilePath(destinationDirectoryUri, path);
    }

    final applicationId = '${metadata.organization}.${metadata.packageName}';
    final technicalFiles = <String, String>{
      'pubspec.yaml': 'name: ${metadata.packageName}\n',
      'android/app/build.gradle.kts':
          'namespace = "$applicationId"\n'
          'applicationId = "$applicationId"\n',
      'android/app/src/main/AndroidManifest.xml':
          '<manifest><application android:label="${metadata.displayName}" /></manifest>',
      'android/app/src/main/kotlin/${metadata.organization.replaceAll('.', '/')}/${metadata.packageName}/MainActivity.kt':
          'package $applicationId\n\nclass MainActivity\n',
      'ios/Runner/Info.plist':
          '<key>CFBundleName</key>\n'
          '<string>${metadata.displayName}</string>',
      'ios/Runner.xcodeproj/project.pbxproj':
          List.filled(6, 'PRODUCT_BUNDLE_IDENTIFIER = $applicationId;').join('\n'),
      'macos/Runner.xcodeproj/project.pbxproj':
          List.filled(3, 'PRODUCT_BUNDLE_IDENTIFIER = $applicationId;').join('\n'),
      'macos/Runner/Info.plist':
          '<key>CFBundleName</key>\n'
          '<string>${metadata.packageName}</string>\n'
          '<key>CFBundleDisplayName</key>\n'
          '<string>${metadata.displayName}</string>',
      'linux/CMakeLists.txt':
          'set(BINARY_NAME "${metadata.packageName}")\n'
          'set(APPLICATION_ID "$applicationId")',
      'macos/Runner/Configs/AppInfo.xcconfig':
          'PRODUCT_NAME = ${metadata.packageName}\n'
          'PRODUCT_BUNDLE_IDENTIFIER = $applicationId\n'
          'PRODUCT_COPYRIGHT = Copyright © 2026 ${metadata.organization}. All rights reserved.',
    };

    for (final entry in technicalFiles.entries) {
      fileManager.addFilePath(
        destinationDirectoryUri,
        entry.key,
        content: entry.value,
      );
    }
    onProgress?.call(1);
  }
}

class _FakeWorkspaceGateway implements SafWorkspaceGateway {
  _FakeWorkspaceGateway(this.fileManager);

  final _FakeFileManagerGateway fileManager;

  @override
  Future<bool> hasPersistedAccess(String uri) async => uri == _rootUri;

  @override
  Future<String> readText(String fileUri) {
    return fileManager.readText(fileUri);
  }

  @override
  Stream<SafWorkspaceEntry> walk(String rootUri) async* {
    Stream<SafWorkspaceEntry> visit(
      String directoryUri,
      String parentPath,
    ) async* {
      final children = await fileManager.listChildren(directoryUri);

      for (final entry in children) {
        final relativePath = parentPath.isEmpty
            ? entry.name
            : '$parentPath/${entry.name}';

        final mappedEntry = SafWorkspaceEntry(
          uri: entry.uri,
          name: entry.name,
          isDirectory: entry.isDirectory,
          relativePath: relativePath,
        );

        yield mappedEntry;

        if (entry.isDirectory) {
          yield* visit(entry.uri, relativePath);
        }
      }
    }

    yield* visit(rootUri, '');
  }

  @override
  Future<SafWorkspaceEntry?> child(
    String rootUri,
    List<String> pathSegments,
  ) async {
    var currentUri = rootUri;

    for (final segment in pathSegments) {
      final children = await fileManager.listChildren(currentUri);
      SafWorkspaceEntry? match;

      for (final entry in children) {
        if (entry.name == segment) {
          match = entry;
          break;
        }
      }

      if (match == null) return null;
      currentUri = match.uri;
    }

    return fileManager.stat(currentUri);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFileManagerGateway implements SafFileManagerGateway {
  final Map<String, SafWorkspaceEntry> _entries = {
    _rootUri: const SafWorkspaceEntry(
      uri: _rootUri,
      name: 'root',
      isDirectory: true,
      relativePath: '',
    ),
  };

  final Map<String, List<String>> _children = {
    _rootUri: <String>[],
  };

  final List<String> createdDirectories = [];
  final Map<String, String> fileContents = {};
  final Set<String> unreadableFileUris = {};
  bool failDelete = false;
  bool failCreateFileBytes = false;
  bool failRootCreateAfterCreate = false;

  SafWorkspaceEntry _addEntry(
    String parentUri,
    String name, {
    required bool isDirectory,
  }) {
    final uri = '$parentUri/$name';
    final entry = SafWorkspaceEntry(
      uri: uri,
      name: name,
      isDirectory: isDirectory,
      relativePath: name,
    );

    _entries[uri] = entry;
    _children.putIfAbsent(parentUri, () => <String>[]).add(uri);

    if (isDirectory) {
      _children.putIfAbsent(uri, () => <String>[]);
    }

    return entry;
  }

  void addDirectoryPath(String rootUri, String path) {
    var currentUri = rootUri;

    for (final segment in path.split('/')) {
      SafWorkspaceEntry? existing;
      for (final uri in _children[currentUri] ?? const <String>[]) {
        final entry = _entries[uri];
        if (entry?.name == segment) {
          existing = entry;
          break;
        }
      }

      if (existing != null) {
        if (!existing.isDirectory) {
          throw StateError('A file blocks directory path: $path');
        }
        currentUri = existing.uri;
      } else {
        currentUri = _addEntry(
          currentUri,
          segment,
          isDirectory: true,
        ).uri;
      }
    }
  }

  void addFilePath(
    String rootUri,
    String path, {
    String content = '',
  }) {
    final segments = path.split('/');
    final fileName = segments.removeLast();
    if (segments.isNotEmpty) {
      addDirectoryPath(rootUri, segments.join('/'));
    }

    var parentUri = rootUri;
    for (final segment in segments) {
      final childUri = '$parentUri/$segment';
      parentUri = childUri;
    }

    String? existingUri;
    for (final uri in _children[parentUri] ?? const <String>[]) {
      if (_entries[uri]?.name == fileName) {
        existingUri = uri;
        break;
      }
    }

    if (existingUri != null) {
      final existing = _entries[existingUri]!;
      if (existing.isDirectory) {
        throw StateError('A directory blocks file path: $path');
      }
      fileContents[existingUri] = content;
      return;
    }

    final entry = _addEntry(parentUri, fileName, isDirectory: false);
    fileContents[entry.uri] = content;
  }

  Future<String> readText(String fileUri) async {
    if (unreadableFileUris.contains(fileUri)) {
      throw StateError('Simulated file read failure: $fileUri');
    }
    if (!fileContents.containsKey(fileUri)) {
      throw StateError('File content not found: $fileUri');
    }
    return fileContents[fileUri]!;
  }

  bool hasPath(String rootUri, String path) {
    final uri = '$rootUri/$path';
    final entry = _entries[uri];
    return entry != null && !entry.isDirectory;
  }

  @override
  Future<List<SafWorkspaceEntry>> listChildren(String directoryUri) async {
    return (_children[directoryUri] ?? const <String>[])
        .map((uri) => _entries[uri])
        .whereType<SafWorkspaceEntry>()
        .toList();
  }

  @override
  Future<SafWorkspaceEntry?> stat(String uri) async => _entries[uri];

  @override
  Future<SafWorkspaceEntry> createDirectory(
    String parentUri,
    String name,
  ) async {
    final existing = await _childByName(parentUri, name);
    if (existing != null) {
      throw StateError('Directory already exists');
    }

    final entry = _addEntry(
      parentUri,
      name,
      isDirectory: true,
    );
    createdDirectories.add(entry.uri);
    if (parentUri == _rootUri && failRootCreateAfterCreate) {
      throw SafGatewayRecoveryException(
        operation: 'createDirectory',
        recoveryUri: entry.uri,
        operationError: StateError('Simulated root creation failure'),
        recoveryError: StateError('Simulated root cleanup failure'),
      );
    }
    return entry;
  }

  @override
  Future<SafWorkspaceEntry> createFileBytes(
    String parentUri,
    String name,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) async {
    if (failCreateFileBytes) {
      throw StateError('Simulated marker creation failure');
    }
    final existing = await _childByName(parentUri, name);
    if (existing != null) return existing;
    return _addEntry(parentUri, name, isDirectory: false);
  }

  Future<SafWorkspaceEntry?> _childByName(
    String parentUri,
    String name,
  ) async {
    for (final uri in _children[parentUri] ?? const <String>[]) {
      final entry = _entries[uri];
      if (entry?.name == name) return entry;
    }
    return null;
  }

  @override
  Future<void> delete(String uri) async {
    final entry = _entries[uri];
    if (entry == null) return;

    if (failDelete) {
      throw StateError('Simulated cleanup failure');
    }
    if ((_children[uri] ?? const <String>[]).isNotEmpty) {
      throw StateError('Directory is not empty');
    }

    _entries.remove(uri);
    _children.remove(uri);
    fileContents.remove(uri);
    unreadableFileUris.remove(uri);

    for (final siblings in _children.values) {
      siblings.remove(uri);
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
