import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/data/saf_workspace_file_system.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

void main() {
  late _FakeSafWorkspaceGateway gateway;
  late SafWorkspaceFileSystem fileSystem;

  setUp(() {
    gateway = _FakeSafWorkspaceGateway(
      files: {
        'lib/main.dart': 'void main() {}',
        'README.md': '# MobIDE',
      },
    );
    fileSystem = SafWorkspaceFileSystem(
      rootUri: 'content://mobide/',
      gateway: gateway,
    );
  });

  test('lists workspace files in sorted immutable order', () async {
    final files = await fileSystem.listFiles();

    expect(files.map((file) => file.path).toList(), [
      'README.md',
      'lib/main.dart',
    ]);
    expect(
      () => files.add(WorkspaceFile(path: 'extra.dart')),
      throwsUnsupportedError,
    );
  });

  test('checks existence and reads file text', () async {
    expect(await fileSystem.exists('lib/main.dart'), isTrue);
    expect(await fileSystem.exists('missing.dart'), isFalse);
    expect(await fileSystem.readFile('lib/main.dart'), 'void main() {}');
  });

  test('writes nested files and creates parent directories', () async {
    await fileSystem.writeFile('lib/src/editor.dart', 'class Editor {}');

    expect(gateway.files['lib/src/editor.dart'], 'class Editor {}');
    expect(await fileSystem.exists('lib/src/editor.dart'), isTrue);
  });

  test('deletes existing files and handles missing files', () async {
    expect(await fileSystem.deleteFile('README.md'), isTrue);
    expect(await fileSystem.exists('README.md'), isFalse);
    expect(await fileSystem.deleteFile('missing.dart'), isFalse);
  });

  test('rejects paths that escape the workspace', () async {
    expect(fileSystem.exists('../outside.dart'), throwsArgumentError);
  });

  test('requires an Android content URI as workspace root', () {
    expect(
      () => SafWorkspaceFileSystem(
        rootUri: 'file:///tmp/project',
        gateway: gateway,
      ),
      throwsArgumentError,
    );
  });

  test('throws when reading a missing file', () {
    expect(fileSystem.readFile('missing.dart'), throwsStateError);
  });
}

class _FakeSafWorkspaceGateway implements SafWorkspaceGateway {
  _FakeSafWorkspaceGateway({Map<String, String> files = const {}})
      : files = Map<String, String>.of(files);

  static const _root = 'content://mobide/';

  final Map<String, String> files;
  final Set<String> directories = {'', 'lib'};

  String _uriFor(String path) => '$_root$path';

  @override
  Future<SafWorkspaceEntry?> pickDirectory() async => null;

  @override
  Future<bool> hasPersistedAccess(String uri) async => true;

  String _pathFor(String uri) {
    if (!uri.startsWith(_root)) {
      throw ArgumentError.value(uri, 'uri', 'URI is outside fake root.');
    }
    return uri.substring(_root.length);
  }

  @override
  Stream<SafWorkspaceEntry> walk(String rootUri) async* {
    for (final entry in files.entries) {
      final segments = entry.key.split('/');
      yield SafWorkspaceEntry(
        uri: _uriFor(entry.key),
        name: segments.last,
        isDirectory: false,
        relativePath: entry.key,
      );
    }
  }

  @override
  Future<SafWorkspaceEntry?> child(
    String rootUri,
    List<String> pathSegments,
  ) async {
    final path = pathSegments.join('/');
    if (files.containsKey(path)) {
      return SafWorkspaceEntry(
        uri: _uriFor(path),
        name: pathSegments.last,
        isDirectory: false,
        relativePath: path,
      );
    }
    if (directories.contains(path)) {
      return SafWorkspaceEntry(
        uri: _uriFor(path),
        name: pathSegments.isEmpty ? 'mobide' : pathSegments.last,
        isDirectory: true,
        relativePath: path,
      );
    }
    return null;
  }

  @override
  Future<String> ensureDirectory(
    String rootUri,
    List<String> pathSegments,
  ) async {
    var current = '';
    for (final segment in pathSegments) {
      current = current.isEmpty ? segment : '$current/$segment';
      directories.add(current);
    }
    return pathSegments.isEmpty ? _root : _uriFor(current);
  }

  @override
  Future<String> readText(String fileUri) async {
    final path = _pathFor(fileUri);
    final content = files[path];
    if (content == null) throw StateError('Missing fake file: $path');
    return content;
  }

  @override
  Future<void> writeText(
    String directoryUri,
    String fileName,
    String content,
  ) async {
    final directory = _pathFor(directoryUri);
    final path = directory.isEmpty ? fileName : '$directory/$fileName';
    files[path] = content;
  }

  @override
  Future<SafWorkspaceEntry> createText(
    String directoryUri,
    String fileName,
    String content,
  ) async {
    final directory = _pathFor(directoryUri);
    final path = directory.isEmpty ? fileName : '$directory/$fileName';

    if (files.containsKey(path)) {
      throw StateError('File already exists: $fileName');
    }

    files[path] = content;
    return SafWorkspaceEntry(
      uri: _uriFor(path),
      name: fileName,
      isDirectory: false,
      relativePath: path,
    );
  }

  @override
  Future<void> delete(String uri) async {
    files.remove(_pathFor(uri));
  }
}
