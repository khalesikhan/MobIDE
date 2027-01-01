import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/application/saf_project_controller.dart';
import 'package:mobide/features/projects/data/saf_project_repository.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';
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

  test('opened project receives shared SAF file operations', () async {
    final gateway = _ControllerGateway();
    final controller = SafProjectController(
      repository: SafProjectRepository(
        gateway: gateway,
        preferences: _ControllerMemoryPreferences(),
      ),
    );
    addTearDown(controller.dispose);

    final project = SafProjectRecord(
      displayName: 'My Project',
      uri: 'content://mobide/project',
      lastOpenedAt: DateTime.utc(2026, 12, 30),
      hasAccess: true,
    );

    gateway.files['content://mobide/project/main.dart'] = 'void main() {}';

    final session = await controller.openProject(project);

    expect(session.hasFileOperations, isTrue);

    final entries = await session.listDirectory();

    expect(entries, hasLength(1));
    expect(entries.single.name, 'main.dart');
    expect(entries.single.path, 'main.dart');

    session.close();
  });

  test('general workspace works without SAF file operations', () async {
    final gateway = _WorkspaceOnlyGateway();
    final controller = SafProjectController(
      repository: SafProjectRepository(
        gateway: gateway,
        preferences: _ControllerMemoryPreferences(),
      ),
    );
    addTearDown(controller.dispose);

    final session = await controller.pickGeneralWorkspace();

    expect(session, isNotNull);
    expect(session!.fileOperations, isNull);

    gateway.delegate.files[
      'content://mobide/workspace/main.dart'
    ] = 'void main() {}';

    final document = await session.openFile('main.dart');
    expect(document.text, 'void main() {}');

    session.updateDocument(
      'main.dart',
      document.copyWith(text: 'void main() { print("saved"); }'),
    );
    await session.saveFile('main.dart');

    expect(
      gateway.delegate.files['content://mobide/workspace/main.dart'],
      'void main() { print("saved"); }',
    );

    session.close();
  });

  test('general workspace receives SAF file operations', () async {
    final gateway = _ControllerGateway();
    final controller = SafProjectController(
      repository: SafProjectRepository(
        gateway: gateway,
        preferences: _ControllerMemoryPreferences(),
      ),
    );
    addTearDown(controller.dispose);

    final session = await controller.pickGeneralWorkspace();

    expect(session, isNotNull);
    expect(session!.fileOperations, isNotNull);

    gateway.files['content://mobide/workspace/main.dart'] = 'void main() {}';

    final entries = await session.listDirectory();

    expect(entries, hasLength(1));
    expect(entries.single.name, 'main.dart');
    expect(entries.single.path, 'main.dart');

    session.close();
  });
}

class _ControllerMemoryPreferences implements SafProjectPreferences {
  final Map<String, String> _values = {};

  @override
  Future<String?> getString(String key) async => _values[key];

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> removeString(String key) async {
    _values.remove(key);
  }
}

class _WorkspaceOnlyGateway implements SafWorkspaceGateway {
  final _ControllerGateway delegate = _ControllerGateway();

  @override
  Future<SafWorkspaceEntry?> pickDirectory() =>
      delegate.pickDirectory();

  @override
  Future<bool> hasPersistedAccess(String uri) =>
      delegate.hasPersistedAccess(uri);

  @override
  Stream<SafWorkspaceEntry> walk(String rootUri) =>
      delegate.walk(rootUri);

  @override
  Future<SafWorkspaceEntry?> child(
    String rootUri,
    List<String> pathSegments,
  ) =>
      delegate.child(rootUri, pathSegments);

  @override
  Future<String> ensureDirectory(
    String rootUri,
    List<String> pathSegments,
  ) =>
      delegate.ensureDirectory(rootUri, pathSegments);

  @override
  Future<String> readText(String fileUri) =>
      delegate.readText(fileUri);

  @override
  Future<void> writeText(
    String directoryUri,
    String fileName,
    String content,
  ) =>
      delegate.writeText(directoryUri, fileName, content);

  @override
  Future<SafWorkspaceEntry> createText(
    String directoryUri,
    String fileName,
    String content,
  ) =>
      delegate.createText(directoryUri, fileName, content);

  @override
  Future<void> delete(String uri) => delegate.delete(uri);
}

class _ControllerGateway
    implements SafWorkspaceGateway, SafFileManagerGateway {
  final Map<String, String> files = {};

  @override
  Future<SafWorkspaceEntry?> pickDirectory() async => const SafWorkspaceEntry(
        uri: 'content://mobide/workspace',
        name: 'Workspace',
        isDirectory: true,
        relativePath: '',
      );

  @override
  Future<bool> hasPersistedAccess(String uri) async => true;

  @override
  Stream<SafWorkspaceEntry> walk(String rootUri) async* {}

  @override
  Future<SafWorkspaceEntry?> child(
    String rootUri,
    List<String> pathSegments,
  ) async {
    final path = pathSegments.join('/');
    final content = files['$rootUri/$path'];
    if (content == null) return null;
    return SafWorkspaceEntry(
      uri: '$rootUri/$path',
      name: pathSegments.last,
      isDirectory: false,
      relativePath: path,
      length: content.length,
    );
  }

  @override
  Future<String> ensureDirectory(
    String rootUri,
    List<String> pathSegments,
  ) async => rootUri;

  @override
  Future<String> readText(String fileUri) async => files[fileUri]!;

  @override
  Future<void> writeText(
    String directoryUri,
    String fileName,
    String content,
  ) async {
    files['$directoryUri/$fileName'] = content;
  }

  @override
  Future<SafWorkspaceEntry> createText(
    String directoryUri,
    String fileName,
    String content,
  ) async {
    final uri = '$directoryUri/$fileName';
    files[uri] = content;
    return SafWorkspaceEntry(
      uri: uri,
      name: fileName,
      isDirectory: false,
      relativePath: fileName,
      length: content.length,
    );
  }

  @override
  Future<List<SafWorkspaceEntry>> listChildren(String directoryUri) async {
    final prefix = '$directoryUri/';
    return [
      for (final entry in files.entries)
        if (entry.key.startsWith(prefix) &&
            !entry.key.substring(prefix.length).contains('/'))
          SafWorkspaceEntry(
            uri: entry.key,
            name: entry.key.substring(prefix.length),
            isDirectory: false,
            relativePath: entry.key.substring(prefix.length),
            length: entry.value.length,
          ),
    ];
  }

  @override
  Future<SafWorkspaceEntry?> stat(String uri) async {
    final content = files[uri];
    if (content == null) return null;
    return SafWorkspaceEntry(
      uri: uri,
      name: uri.split('/').last,
      isDirectory: false,
      relativePath: uri.split('/').last,
      length: content.length,
    );
  }

  @override
  Future<SafWorkspaceEntry> createDirectory(
    String parentUri,
    String name,
  ) async => throw UnimplementedError();

  @override
  Future<SafWorkspaceEntry> createFile(
    String parentUri,
    String name,
    String content,
  ) async => throw UnimplementedError();

  @override
  Future<SafWorkspaceEntry> createFileBytes(
    String parentUri,
    String name,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) async => throw UnimplementedError();

  @override
  Future<SafWorkspaceEntry> rename(String uri, String newName) async =>
      throw UnimplementedError();

  @override
  Future<SafWorkspaceEntry> copy(
    String uri,
    String destinationDirectoryUri,
  ) async => throw UnimplementedError();

  @override
  Future<SafWorkspaceEntry> move(
    String uri,
    String destinationDirectoryUri,
  ) async => throw UnimplementedError();

  @override
  Future<void> delete(String uri) async {}
}

class _ThrowingPreferences implements SafProjectPreferences {
  @override
  Future<String?> getString(String key) async {
    throw StateError('Simulated recent-project read failure.');
  }

  @override
  Future<void> setString(String key, String value) async {}

  @override
  Future<void> removeString(String key) async {
    throw StateError('Simulated recent-project read failure.');
  }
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
