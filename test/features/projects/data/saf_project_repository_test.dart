import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/data/saf_project_repository.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';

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

    expect(record.name, 'My Dart App');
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
    expect(record!.name, 'MobIDE');
    expect(record.uri, 'content://mobide/project');
    expect(record.hasAccess, isTrue);

    final recent = await repository.loadRecentProjects();
    expect(recent, hasLength(1));
    expect(recent.single.name, 'MobIDE');
    expect(recent.single.hasAccess, isTrue);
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

    expect(recent.map((item) => item.name).toList(), ['First', 'Second']);
  });

  test('keeps only the twelve most recently selected projects', () async {
    for (var index = 0; index < 14; index++) {
      gateway.selectedDirectory = _directory('Project $index');
      await repository.pickAndRememberProject();
    }

    final recent = await repository.loadRecentProjects();

    expect(recent, hasLength(12));
    expect(recent.first.name, 'Project 13');
    expect(recent.last.name, 'Project 2');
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
    expect(recent.single.name, 'Renamed Display Name');
    expect(recent.single.uri, projectUri);
    expect(recent.single.hasAccess, isTrue);
  });

  test('ignores malformed JSON in recent project storage', () async {
    preferences.values['mobide.recent_projects'] = '{invalid json';

    final recent = await repository.loadRecentProjects();

    expect(recent, isEmpty);
  });

  test('skips invalid records while loading valid recent projects', () async {
    preferences.values['mobide.recent_projects'] =
        '[{"name":"","uri":"content://invalid","lastOpenedAt":1},'
        '{"name":"Valid","uri":"content://mobide/valid","lastOpenedAt":1000}]';

    final recent = await repository.loadRecentProjects();

    expect(recent, hasLength(1));
    expect(recent.single.name, 'Valid');
    expect(recent.single.hasAccess, isTrue);
  });

  test('editing project info changes only the recent display name', () async {
    await repository.pickAndRememberProject();
    await repository.updateProjectInfo('content://mobide/project', 'Display Name');

    final recent = await repository.loadRecentProjects();
    expect(recent.single.name, 'Display Name');
    expect(recent.single.uri, 'content://mobide/project');
    expect(gateway.selectedDirectory?.name, 'MobIDE');
  });

  test('renaming a project updates its stored URI and preserves files', () async {
    await repository.pickAndRememberProject();
    gateway.createdFiles['content://mobide/project/main.dart'] = 'void main() {}';
    gateway.createdBinaryFiles['content://mobide/project/template.zip'] =
        Uint8List.fromList([0, 1, 127, 128, 255]);

    await repository.renameProject('content://mobide/project', 'Renamed');

    final recent = await repository.loadRecentProjects();
    expect(recent.single.name, 'Renamed');
    expect(recent.single.uri, 'content://mobide/Renamed');
    expect(gateway.createdFiles['content://mobide/Renamed/main.dart'],
        'void main() {}');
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
  Stream<SafWorkspaceEntry> walk(String rootUri) async* {}

  final Map<String, String> createdFiles = {};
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
  ) async =>
      rootUri;

  @override
  Future<String> readText(String fileUri) async => '';

  @override
  Future<void> writeText(
    String directoryUri,
    String fileName,
    String content,
  ) async {}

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
}
