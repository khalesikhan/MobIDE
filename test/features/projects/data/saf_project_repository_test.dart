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

  test('creates Dart main.dart and remembers the entered project name',
      () async {
    final location = await repository.pickProjectLocation();

    final record = await repository.createProject(
      name: '  My Dart App  ',
      location: location!,
      languageId: 'dart',
    );

    expect(record.name, 'My Dart App');
    expect(gateway.createdFiles['content://mobide/project/main.dart'],
        contains("void main()"));
    expect((await repository.loadRecentProjects()).single.name, 'My Dart App');
  });

  test('does not overwrite an existing main.dart', () async {
    gateway.createdFiles['content://mobide/project/main.dart'] = 'existing';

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
      gateway.createdFiles['content://mobide/project/main.dart'],
      'existing',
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

class _FakeGateway implements SafWorkspaceGateway {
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

  @override
  Future<SafWorkspaceEntry?> child(
    String rootUri,
    List<String> pathSegments,
  ) async {
    final fileName = pathSegments.join('/');
    final content = createdFiles['$rootUri/$fileName'];
    if (content == null) return null;

    return SafWorkspaceEntry(
      uri: '$rootUri/$fileName',
      name: pathSegments.last,
      isDirectory: false,
      relativePath: fileName,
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
    if (createdFiles.containsKey(uri)) {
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

  @override
  Future<void> delete(String uri) async {
    createdFiles.remove(uri);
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
