import 'dart:async';
import 'dart:typed_data';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/application/saf_file_manager_service.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';

void main() {
  late _FakeSafFileManagerGateway gateway;
  late SafFileManagerService service;

  setUp(() {
    gateway = _FakeSafFileManagerGateway(
      files: {
        'README.md': '# MobIDE',
        'lib/main.dart': 'void main() {}',
        'lib/src/editor.dart': 'class Editor {}',
      },
      directories: {
        'lib',
        'lib/src',
        'assets',
      },
    );

    service = SafFileManagerService(
      rootUri: _FakeSafFileManagerGateway.rootUri,
      gateway: gateway,
    );
  });

  test('lists root entries with directories first and immutable result',
      () async {
    final entries = await service.listDirectory();

    expect(
      entries.map((entry) => entry.name).toList(),
      ['assets', 'lib', 'README.md'],
    );

    expect(
      entries.map((entry) => entry.relativePath).toList(),
      ['assets', 'lib', 'README.md'],
    );

    expect(
      () => entries.add(
        const SafWorkspaceEntry(
          uri: 'content://mobide/extra',
          name: 'extra',
          isDirectory: false,
          relativePath: 'extra',
        ),
      ),
      throwsUnsupportedError,
    );
  });

  test('lists nested directory with root-relative paths', () async {
    final entries = await service.listDirectory('lib');

    expect(
      entries.map((entry) => entry.relativePath).toList(),
      ['lib/src', 'lib/main.dart'],
    );
  });

  test('returns file properties and metadata', () async {
    final entry = await service.getProperties('lib/main.dart');

    expect(entry.name, 'main.dart');
    expect(entry.relativePath, 'lib/main.dart');
    expect(entry.isDirectory, isFalse);
    expect(entry.length, 'void main() {}'.length);
    expect(entry.mimeType, 'text/plain');
  });

  test('creates directories and files in nested directories', () async {
    final directory = await service.createDirectory('lib', 'models');

    expect(directory.relativePath, 'lib/models');
    expect(directory.isDirectory, isTrue);

    final file = await service.createFile(
      'lib/models',
      'user.dart',
      content: 'class User {}',
    );

    expect(file.relativePath, 'lib/models/user.dart');
    expect(file.isDirectory, isFalse);
    expect(gateway.files['lib/models/user.dart'], 'class User {}');
  });

  test('creates binary files without changing their bytes', () async {
    final bytes = Uint8List.fromList([0, 1, 127, 128, 255, 80, 75]);

    final file = await service.createFileBytes(
      'assets',
      'template.zip',
      bytes,
      mimeType: 'application/zip',
    );

    expect(file.name, 'template.zip');
    expect(file.relativePath, 'assets/template.zip');
    expect(file.isDirectory, isFalse);
    expect(file.mimeType, 'application/zip');
    expect(
      latin1.encode(gateway.files['assets/template.zip']!),
      bytes,
    );
  });

  test('snapshots binary bytes before asynchronous gateway work', () async {
    final originalBytes = [0, 1, 127, 128, 255, 80, 75];
    final bytes = Uint8List.fromList(originalBytes);
    final started = Completer<void>();
    final release = Completer<void>();

    gateway.createFileBytesStarted = started;
    gateway.createFileBytesGate = release.future;

    final pending = service.createFileBytes(
      'assets',
      'template.zip',
      bytes,
      mimeType: 'application/zip',
    );

    await started.future;
    bytes.fillRange(0, bytes.length, 42);
    release.complete();

    final file = await pending;

    expect(file.relativePath, 'assets/template.zip');
    expect(
      latin1.encode(gateway.files['assets/template.zip']!),
      originalBytes,
    );
  });

  test('uses the actual name returned by the storage gateway', () async {
    gateway.nextActualName = 'normalized-folder';
    final directory = await service.createDirectory('', 'requested-folder');

    expect(directory.name, 'normalized-folder');
    expect(directory.relativePath, 'normalized-folder');

    gateway.nextActualName = 'normalized.dart';
    final file = await service.createFile('', 'requested.dart');

    expect(file.name, 'normalized.dart');
    expect(file.relativePath, 'normalized.dart');

    gateway.nextActualName = 'renamed.dart';
    final renamed = await service.rename('README.md', 'new-name.md');

    expect(renamed.name, 'renamed.dart');
    expect(renamed.relativePath, 'renamed.dart');

    gateway.nextActualName = 'copied.dart';
    final copied = await service.copy('lib/main.dart', 'assets');

    expect(copied.name, 'copied.dart');
    expect(copied.relativePath, 'assets/copied.dart');

    gateway.nextActualName = 'moved.dart';
    final moved = await service.move('lib/src/editor.dart', 'assets');

    expect(moved.name, 'moved.dart');
    expect(moved.relativePath, 'assets/moved.dart');
  });

  test('rejects duplicate names when creating files or directories', () async {
    expect(
      service.createFile('', 'README.md'),
      throwsStateError,
    );

    expect(
      service.createFileBytes(
        '',
        'README.md',
        Uint8List.fromList([1, 2, 3]),
      ),
      throwsStateError,
    );

    expect(
      service.createDirectory('', 'lib'),
      throwsStateError,
    );
  });

  test('rejects duplicate destination names when renaming or copying',
      () async {
    expect(
      service.rename('README.md', 'lib'),
      throwsStateError,
    );

    expect(
      service.copy('README.md', ''),
      throwsStateError,
    );
  });

  test('renames files and preserves their contents', () async {
    final renamed = await service.rename('README.md', 'GUIDE.md');

    expect(renamed.relativePath, 'GUIDE.md');
    expect(gateway.files['GUIDE.md'], '# MobIDE');
    expect(gateway.files.containsKey('README.md'), isFalse);
  });

  test('copies files into another directory', () async {
    final copied = await service.copy('README.md', 'assets');

    expect(copied.relativePath, 'assets/README.md');
    expect(gateway.files['README.md'], '# MobIDE');
    expect(gateway.files['assets/README.md'], '# MobIDE');
  });

  test('copies files with a custom name without changing the source', () async {
    final copied = await service.copyAs(
      'README.md',
      'assets',
      'GUIDE_copy_01.md',
    );

    expect(copied.name, 'GUIDE_copy_01.md');
    expect(copied.relativePath, 'assets/GUIDE_copy_01.md');
    expect(gateway.files['README.md'], '# MobIDE');
    expect(gateway.files['assets/GUIDE_copy_01.md'], '# MobIDE');
  });

  test('rejects an existing custom copy name without overwriting it', () async {
    await expectLater(
      service.copyAs('README.md', '', 'lib'),
      throwsStateError,
    );

    expect(gateway.files['README.md'], '# MobIDE');
    expect(gateway.directories, contains('lib'));
  });

  test('copies directories recursively with a custom name', () async {
    final copied = await service.copyAs(
      'lib',
      'assets',
      'lib_copy_01',
    );

    expect(copied.relativePath, 'assets/lib_copy_01');
    expect(gateway.directories, contains('assets/lib_copy_01'));
    expect(
      gateway.files['assets/lib_copy_01/main.dart'],
      'void main() {}',
    );
    expect(
      gateway.files['assets/lib_copy_01/src/editor.dart'],
      'class Editor {}',
    );
    expect(gateway.directories, contains('lib'));
    expect(gateway.files['lib/main.dart'], 'void main() {}');
  });

  test('moves files into another directory', () async {
    final moved = await service.move('README.md', 'assets');

    expect(moved.relativePath, 'assets/README.md');
    expect(gateway.files.containsKey('README.md'), isFalse);
    expect(gateway.files['assets/README.md'], '# MobIDE');
  });


  test('move preserves source when copy fails', () async {
    gateway.failCopyAtPath = 'README.md';

    await expectLater(
      service.move('README.md', 'assets'),
      throwsA(isA<StateError>()),
    );

    expect(gateway.files['README.md'], '# MobIDE');
    expect(gateway.files.containsKey('assets/README.md'), isFalse);
  });

  test('move cleans destination when path validation fails', () async {
    await expectLater(
      service.move(
        'README.md',
        'assets',
        validatePathMappings: (_) {
          throw StateError('Simulated validation failure');
        },
      ),
      throwsA(isA<StateError>()),
    );

    expect(gateway.files['README.md'], '# MobIDE');
    expect(gateway.files.containsKey('assets/README.md'), isFalse);
  });

  test('move cleans copied item when source deletion fails', () async {
    gateway.failDeletePaths.add('README.md');

    await expectLater(
      service.move('README.md', 'assets'),
      throwsA(isA<StateError>()),
    );

    expect(gateway.files['README.md'], '# MobIDE');
    expect(gateway.files.containsKey('assets/README.md'), isFalse);
  });

  test('move reports recovery failure when cleanup also fails', () async {
    gateway.failDeletePaths
      ..add('README.md')
      ..add('assets/README.md');

    await expectLater(
      service.move('README.md', 'assets'),
      throwsA(isA<SafFileManagerRecoveryException>()),
    );

    expect(gateway.files['README.md'], '# MobIDE');
    expect(gateway.files['assets/README.md'], '# MobIDE');
  });

  test('move uses the actual name returned by SAF', () async {
    gateway.nextActualName = 'renamed.md';

    final moved = await service.move('README.md', 'assets');

    expect(moved.name, 'renamed.md');
    expect(moved.relativePath, 'assets/renamed.md');
    expect(gateway.files['assets/renamed.md'], '# MobIDE');
    expect(gateway.files.containsKey('README.md'), isFalse);
  });

  test('copies directories recursively', () async {
    final copied = await service.copy('lib', 'assets');

    expect(copied.relativePath, 'assets/lib');
    expect(gateway.directories, contains('assets/lib'));
    expect(
      gateway.files['assets/lib/main.dart'],
      'void main() {}',
    );
    expect(
      gateway.files['assets/lib/src/editor.dart'],
      'class Editor {}',
    );

    expect(gateway.files.containsKey('lib/main.dart'), isTrue);
  });

  test('moves directories recursively', () async {
    final moved = await service.move('lib', 'assets');

    expect(moved.relativePath, 'assets/lib');
    expect(gateway.directories, contains('assets/lib'));
    expect(
      gateway.files['assets/lib/main.dart'],
      'void main() {}',
    );
    expect(gateway.files.containsKey('lib/main.dart'), isFalse);
  });

  test('moves multiple files and returns their path mappings', () async {
    final result = await service.moveMany(
      ['README.md', 'lib/main.dart'],
      'assets',
    );

    expect(result.isComplete, isTrue);
    expect(result.error, isNull);
    expect(
      result.movedEntries.map((entry) => entry.relativePath).toList(),
      ['assets/README.md', 'assets/main.dart'],
    );
    expect(result.pathMappings, {
      'README.md': 'assets/README.md',
      'lib/main.dart': 'assets/main.dart',
    });
    expect(gateway.files['assets/README.md'], '# MobIDE');
    expect(gateway.files['assets/main.dart'], 'void main() {}');
    expect(gateway.files.containsKey('README.md'), isFalse);
    expect(gateway.files.containsKey('lib/main.dart'), isFalse);
  });

  test('moves a directory and maps all descendants', () async {
    final result = await service.moveMany(['lib'], 'assets');

    expect(result.isComplete, isTrue);
    expect(result.pathMappings, {
      'lib': 'assets/lib',
      'lib/main.dart': 'assets/lib/main.dart',
      'lib/src': 'assets/lib/src',
      'lib/src/editor.dart': 'assets/lib/src/editor.dart',
    });
    expect(gateway.files['assets/lib/main.dart'], 'void main() {}');
    expect(gateway.files['assets/lib/src/editor.dart'], 'class Editor {}');
    expect(gateway.directories, contains('assets/lib/src'));
    expect(gateway.directories, isNot(contains('lib')));
  });

  test('does not move a selected child twice when its parent is selected',
      () async {
    final result = await service.moveMany(
      ['lib/main.dart', 'lib'],
      'assets',
    );

    expect(result.isComplete, isTrue);
    expect(result.movedEntries, hasLength(1));
    expect(result.movedEntries.single.relativePath, 'assets/lib');
    expect(
      result.pathMappings.keys,
      containsAll([
        'lib',
        'lib/main.dart',
        'lib/src',
        'lib/src/editor.dart',
      ]),
    );
    expect(gateway.files['assets/lib/main.dart'], 'void main() {}');
    expect(gateway.files.containsKey('assets/lib/main.dart'), isTrue);
  });

  test('reports successfully moved items when a later move fails', () async {
    gateway.failCopyAtPath = 'lib/main.dart';

    final result = await service.moveMany(
      ['README.md', 'lib/main.dart'],
      'assets',
    );

    expect(result.isComplete, isFalse);
    expect(result.error, isA<StateError>());
    expect(result.errors.keys, contains('lib/main.dart'));
    expect(result.errors['lib/main.dart'], isA<StateError>());
    expect(result.movedEntries, hasLength(1));
    expect(result.movedEntries.single.relativePath, 'assets/README.md');
    expect(result.pathMappings, {
      'README.md': 'assets/README.md',
    });
    expect(gateway.files['assets/README.md'], '# MobIDE');
    expect(gateway.files.containsKey('README.md'), isFalse);
    expect(gateway.files['lib/main.dart'], 'void main() {}');
  });

  test('continues moving unique items after a destination name collision',
      () async {
    gateway = _FakeSafFileManagerGateway(
      files: {
        'README.md': '# source',
        'lib/main.dart': 'void main() {}',
        'assets/README.md': '# existing',
      },
      directories: {'lib', 'assets'},
    );
    service = SafFileManagerService(
      rootUri: _FakeSafFileManagerGateway.rootUri,
      gateway: gateway,
    );

    final result = await service.moveMany(
      ['README.md', 'lib/main.dart'],
      'assets',
    );

    expect(result.isComplete, isFalse);
    expect(result.errors.keys, ['README.md']);
    expect(result.movedEntries.map((entry) => entry.relativePath),
        ['assets/main.dart']);
    expect(gateway.files['assets/README.md'], '# existing');
    expect(gateway.files['assets/main.dart'], 'void main() {}');
    expect(gateway.files['README.md'], '# source');
    expect(gateway.files.containsKey('lib/main.dart'), isFalse);
  });

  test('continues moving a selected child when its parent move fails',
      () async {
    gateway.failCopyAtPath = 'lib';

    final result = await service.moveMany(
      ['lib', 'lib/main.dart'],
      'assets',
    );

    expect(result.isComplete, isFalse);
    expect(result.errors.keys, contains('lib'));
    expect(result.errors['lib'], isA<StateError>());
    expect(
      result.movedEntries.map((entry) => entry.relativePath),
      ['assets/main.dart'],
    );
    expect(result.pathMappings, {
      'lib/main.dart': 'assets/main.dart',
    });
    expect(gateway.directories, contains('lib'));
    expect(gateway.files.containsKey('lib/main.dart'), isFalse);
    expect(gateway.files['assets/main.dart'], 'void main() {}');
  });

  test('deletes directories recursively', () async {
    await service.delete('lib');

    expect(gateway.directories, isNot(contains('lib')));
    expect(gateway.directories, isNot(contains('lib/src')));
    expect(gateway.files.containsKey('lib/main.dart'), isFalse);
    expect(gateway.files.containsKey('lib/src/editor.dart'), isFalse);
    expect(gateway.files.containsKey('README.md'), isTrue);
  });

  test('rejects paths that escape the project root', () async {
    expect(
      service.listDirectory('../outside'),
      throwsArgumentError,
    );

    expect(
      service.getProperties('../outside.dart'),
      throwsArgumentError,
    );

    expect(
      service.delete('../outside.dart'),
      throwsArgumentError,
    );
  });

  test('rejects names containing path separators', () async {
    expect(
      service.createFile('', 'folder/file.dart'),
      throwsArgumentError,
    );

    expect(
      service.createDirectory('', 'folder/subfolder'),
      throwsArgumentError,
    );
  });

  test('rejects copying or moving a directory into itself or descendant',
      () async {
    expect(
      service.copy('lib', 'lib'),
      throwsArgumentError,
    );

    expect(
      service.copy('lib', 'lib/src'),
      throwsArgumentError,
    );

    expect(
      service.move('lib', 'lib/src'),
      throwsArgumentError,
    );
  });

  test('rejects non-directory destination paths', () async {
    expect(
      service.copy('README.md', 'lib/main.dart'),
      throwsStateError,
    );

    expect(
      service.move('README.md', 'lib/main.dart'),
      throwsStateError,
    );
  });

  test('moving an item to its current parent is a no-op', () async {
    final moved = await service.move('lib/main.dart', 'lib');

    expect(moved.relativePath, 'lib/main.dart');
    expect(gateway.files.containsKey('lib/main.dart'), isTrue);
  });

  test('requires an Android content URI as project root', () {
    expect(
      () => SafFileManagerService(
        rootUri: 'file:///tmp/project',
        gateway: gateway,
      ),
      throwsArgumentError,
    );
  });
}

class _FakeSafFileManagerGateway
    implements SafFileManagerGateway, SafWorkspaceCopyWithNameGateway {
  _FakeSafFileManagerGateway({
    Map<String, String> files = const {},
    Set<String> directories = const {},
  }) {
    _nodes[''] = _FakeNode.directory('');

    for (final directory in directories) {
      _nodes[directory] = _FakeNode.directory(
        directory.split('/').last,
      );
    }

    for (final entry in files.entries) {
      _nodes[entry.key] = _FakeNode.file(
        entry.key.split('/').last,
        entry.value,
      );
    }
  }

  static const rootUri = 'content://mobide/';

  final Map<String, _FakeNode> _nodes = {};

  String? nextActualName;
  Future<void>? createFileBytesGate;
  Completer<void>? createFileBytesStarted;
  String? failCopyAtPath;
  final Set<String> failDeletePaths = {};

  Map<String, String> get files => {
        for (final entry in _nodes.entries)
          if (!entry.value.isDirectory) entry.key: entry.value.content!,
      };

  Set<String> get directories => {
        for (final entry in _nodes.entries)
          if (entry.value.isDirectory && entry.key.isNotEmpty) entry.key,
      };

  String _uriFor(String path) => '$rootUri$path';

  String _pathFor(String uri) {
    if (!uri.startsWith(rootUri)) {
      throw ArgumentError.value(uri, 'uri', 'URI is outside fake root.');
    }
    return uri.substring(rootUri.length);
  }

  String _parentOf(String path) {
    final index = path.lastIndexOf('/');
    return index < 0 ? '' : path.substring(0, index);
  }

  String _actualName(String requested) {
    final result = nextActualName ?? requested;
    nextActualName = null;
    return result;
  }

  SafWorkspaceEntry _entry(String path) {
    final node = _nodes[path];
    if (node == null) {
      throw StateError('Missing fake entry: $path');
    }

    return SafWorkspaceEntry(
      uri: _uriFor(path),
      name: node.name,
      isDirectory: node.isDirectory,
      relativePath: path,
      length: node.content?.length ?? 0,
      lastModified: 123,
      mimeType: node.mimeType,
    );
  }

  List<String> _descendants(String path) {
    final prefix = path.isEmpty ? '' : '$path/';
    return _nodes.keys
        .where((candidate) =>
            candidate != path && candidate.startsWith(prefix))
        .toList();
  }

  void _requireDirectory(String path) {
    final node = _nodes[path];
    if (node == null || !node.isDirectory) {
      throw StateError('Not a directory: $path');
    }
  }

  void _requireAvailable(String path) {
    if (_nodes.containsKey(path)) {
      throw StateError('An item already exists: $path');
    }
  }

  void _copySubtree(String source, String destination) {
    final paths = [source, ..._descendants(source)]
      ..sort((a, b) => a.length.compareTo(b.length));

    for (final oldPath in paths) {
      final suffix = oldPath == source
          ? ''
          : oldPath.substring(source.length);
      final newPath = '$destination$suffix';
      final oldNode = _nodes[oldPath]!;

      _nodes[newPath] = oldNode.copy();
    }
  }

  void _moveSubtree(String source, String destination) {
    final paths = [source, ..._descendants(source)]
      ..sort((a, b) => b.length.compareTo(a.length));

    final movedNodes = <String, _FakeNode>{};

    for (final oldPath in paths) {
      final suffix = oldPath == source
          ? ''
          : oldPath.substring(source.length);
      movedNodes['$destination$suffix'] = _nodes.remove(oldPath)!;
    }

    _nodes.addAll(movedNodes);
  }

  @override
  Future<List<SafWorkspaceEntry>> listChildren(String directoryUri) async {
    final directory = _pathFor(directoryUri);
    _requireDirectory(directory);

    final children = _nodes.keys
        .where((path) => path.isNotEmpty && _parentOf(path) == directory)
        .toList();

    return children.map(_entry).toList();
  }

  @override
  Future<SafWorkspaceEntry?> stat(String uri) async {
    final path = _pathFor(uri);
    return _nodes.containsKey(path) ? _entry(path) : null;
  }

  @override
  Future<SafWorkspaceEntry> createDirectory(
    String parentUri,
    String name,
  ) async {
    final parent = _pathFor(parentUri);
    _requireDirectory(parent);

    final actualName = _actualName(name);
    final path = parent.isEmpty ? actualName : '$parent/$actualName';

    _requireAvailable(path);
    _nodes[path] = _FakeNode.directory(actualName);

    return _entry(path);
  }

  @override
  Future<SafWorkspaceEntry> createFile(
    String parentUri,
    String name,
    String content,
  ) async {
    final parent = _pathFor(parentUri);
    _requireDirectory(parent);

    final actualName = _actualName(name);
    final path = parent.isEmpty ? actualName : '$parent/$actualName';

    _requireAvailable(path);
    _nodes[path] = _FakeNode.file(actualName, content);

    return _entry(path);
  }

  @override
  Future<SafWorkspaceEntry> createFileBytes(
    String parentUri,
    String name,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) async {
    createFileBytesStarted?.complete();
    await createFileBytesGate;
    final parent = _pathFor(parentUri);
    _requireDirectory(parent);

    final actualName = _actualName(name);
    final path = parent.isEmpty ? actualName : '$parent/$actualName';

    _requireAvailable(path);
    _nodes[path] = _FakeNode.file(
      actualName,
      latin1.decode(bytes),
      mimeType: mimeType,
    );

    return _entry(path);
  }

  @override
  Future<SafWorkspaceEntry> rename(
    String uri,
    String newName,
  ) async {
    final source = _pathFor(uri);
    final node = _nodes[source];

    if (node == null) throw StateError('Missing item: $source');

    final parent = _parentOf(source);
    final actualName = _actualName(newName);
    final destination =
        parent.isEmpty ? actualName : '$parent/$actualName';

    _requireAvailable(destination);
    _moveSubtree(source, destination);
    _nodes[destination]!.name = actualName;

    return _entry(destination);
  }

  @override
  Future<SafWorkspaceEntry> copy(
    String uri,
    String destinationDirectoryUri,
  ) async {
    final source = _pathFor(uri);
    final destinationDirectory = _pathFor(destinationDirectoryUri);

    if (source == failCopyAtPath) {
      throw StateError('Simulated copy failure: $source');
    }


    _requireDirectory(destinationDirectory);

    final sourceNode = _nodes[source];
    if (sourceNode == null) throw StateError('Missing item: $source');

    final actualName = _actualName(sourceNode.name);
    final destination = destinationDirectory.isEmpty
        ? actualName
        : '$destinationDirectory/$actualName';

    _requireAvailable(destination);
    _copySubtree(source, destination);
    _nodes[destination]!.name = actualName;

    return _entry(destination);
  }

  @override
  Future<SafWorkspaceEntry> copyAs(
    String uri,
    String destinationDirectoryUri,
    String destinationName,
  ) async {
    final source = _pathFor(uri);
    final destinationDirectory = _pathFor(destinationDirectoryUri);

    if (source == failCopyAtPath) {
      throw StateError('Simulated copy failure: $source');
    }

    _requireDirectory(destinationDirectory);
    final sourceNode = _nodes[source];
    if (sourceNode == null) throw StateError('Missing item: $source');

    final destination = destinationDirectory.isEmpty
        ? destinationName
        : '$destinationDirectory/$destinationName';

    _requireAvailable(destination);
    _copySubtree(source, destination);
    _nodes[destination]!.name = destinationName;

    return _entry(destination);
  }

  @override
  Future<SafWorkspaceEntry> move(
    String uri,
    String destinationDirectoryUri,
  ) async {
    final source = _pathFor(uri);
    final destinationDirectory = _pathFor(destinationDirectoryUri);

        _requireDirectory(destinationDirectory);

    final sourceNode = _nodes[source];
    if (sourceNode == null) throw StateError('Missing item: $source');

    final actualName = _actualName(sourceNode.name);
    final destination = destinationDirectory.isEmpty
        ? actualName
        : '$destinationDirectory/$actualName';

    _requireAvailable(destination);
    _moveSubtree(source, destination);
    _nodes[destination]!.name = actualName;

    return _entry(destination);
  }

  @override
  Future<void> delete(String uri) async {
    final path = _pathFor(uri);

    if (failDeletePaths.contains(path)) {
      throw StateError('Simulated delete failure: $path');
    }


    if (!_nodes.containsKey(path)) {
      throw StateError('Missing item: $path');
    }

    for (final descendant in _descendants(path)) {
      _nodes.remove(descendant);
    }

    _nodes.remove(path);
  }
}

class _FakeNode {
  _FakeNode.directory(this.name)
      : isDirectory = true,
        content = null,
        mimeType = null;

  _FakeNode.file(
    this.name,
    this.content, {
    this.mimeType = 'text/plain',
  }) : isDirectory = false;

  String name;
  final bool isDirectory;
  final String? content;
  final String? mimeType;

  _FakeNode copy() {
    return isDirectory
        ? _FakeNode.directory(name)
        : _FakeNode.file(name, content!, mimeType: mimeType);
  }
}
