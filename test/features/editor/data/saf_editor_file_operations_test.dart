import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/editor/application/editor_file_operations.dart';
import 'package:mobide/features/editor/data/saf_editor_file_operations.dart';
import 'package:mobide/features/projects/application/saf_file_manager_service.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';

void main() {
  late _FakeSafFileManagerGateway gateway;
  late SafEditorFileOperations operations;

  setUp(() {
    gateway = _FakeSafFileManagerGateway({
      'README.md': _FakeNode.file('README.md', 'read me'),
      'a.txt': _FakeNode.file('a.txt', 'A'),
      'b.txt': _FakeNode.file('b.txt', 'B'),
      'lib': _FakeNode.directory('lib'),
      'lib/main.dart': _FakeNode.file(
        'main.dart',
        'void main() {}',
        mimeType: 'text/x-dart',
        lastModified: 123,
      ),
    });

    operations = SafEditorFileOperations(
      SafFileManagerService(
        rootUri: _FakeSafFileManagerGateway.rootUri,
        gateway: gateway,
      ),
    );
  });

  test('maps directory entries and returns an unmodifiable list', () async {
    final entries = await operations.listDirectory('lib');

    expect(entries, hasLength(1));
    expect(entries.single.path, 'lib/main.dart');
    expect(entries.single.name, 'main.dart');
    expect(entries.single.isDirectory, isFalse);
    expect(entries.single.length, 'void main() {}'.length);
    expect(entries.single.lastModified, 123);
    expect(entries.single.mimeType, 'text/x-dart');

    expect(
      () => entries.add(
        const EditorFileEntry(
          path: 'lib/other.dart',
          name: 'other.dart',
          isDirectory: false,
        ),
      ),
      throwsUnsupportedError,
    );
  });

  test('converts created, copied, moved and renamed entries', () async {
    final directory = await operations.createDirectory('', 'src');
    expect(directory.path, 'src');
    expect(directory.name, 'src');
    expect(directory.isDirectory, isTrue);

    final file = await operations.createFile(
      'src',
      'app.dart',
      content: 'void main() {}',
    );
    expect(file.path, 'src/app.dart');
    expect(file.name, 'app.dart');
    expect(file.isDirectory, isFalse);
    expect(file.mimeType, 'text/plain');

    final copied = await operations.copy('README.md', 'src');
    expect(copied.path, 'src/README.md');
    expect(copied.name, 'README.md');

    final moved = await operations.move('a.txt', 'src');
    expect(moved.path, 'src/a.txt');

    final renamed = await operations.rename('src/app.dart', 'main.dart');
    expect(renamed.path, 'src/main.dart');
    expect(renamed.name, 'main.dart');

    await operations.delete('src/README.md');
    final remainingEntries = await operations.listDirectory('src');
    expect(
      remainingEntries.map((entry) => entry.name).toList(),
      ['a.txt', 'main.dart'],
    );
  });

  test('copies an entry using the requested destination name', () async {
    final copied = await operations.copyAs(
      'README.md',
      'lib',
      'PROJECT_README.md',
    );

    expect(copied.path, 'lib/PROJECT_README.md');
    expect(copied.name, 'PROJECT_README.md');

    final entries = await operations.listDirectory('lib');
    expect(
      entries.map((entry) => entry.name).toList(),
      containsAll(['main.dart', 'PROJECT_README.md']),
    );
    expect(
      (await operations.listDirectory('')).map((entry) => entry.name),
      contains('README.md'),
    );
  });

  test('deletes an entry and returns its exact SAF URI', () async {
    final deletedUri = await operations.deleteAndGetUri('lib/main.dart');

    expect(deletedUri, '${_FakeSafFileManagerGateway.rootUri}/lib/main.dart');
    expect(await operations.listDirectory('lib'), isEmpty);
  });

  test('forwards rename path mappings to the validation callback', () async {
    Map<String, String>? receivedMappings;

    final renamed = await operations.rename(
      'lib',
      'source',
      validatePathMappings: (mappings) {
        receivedMappings = Map<String, String>.of(mappings);
      },
    );

    expect(renamed.path, 'source');
    expect(receivedMappings, {
      'lib': 'source',
      'lib/main.dart': 'source/main.dart',
    });
  });

  test('converts moveMany results and preserves immutable mappings', () async {
    Map<String, String>? receivedMappings;

    final result = await operations.moveMany(
      ['a.txt', 'b.txt'],
      'lib',
      validatePathMappings: (mappings) {
        receivedMappings ??= <String, String>{};
        receivedMappings!.addAll(mappings);
      },
    );

    expect(result.isComplete, isTrue);
    expect(result.error, isNull);
    expect(
      result.movedEntries.map((entry) => entry.path).toList(),
      ['lib/a.txt', 'lib/b.txt'],
    );
    expect(result.pathMappings, {
      'a.txt': 'lib/a.txt',
      'b.txt': 'lib/b.txt',
    });
    expect(receivedMappings, result.pathMappings);

    expect(
      () => result.movedEntries.add(
        const EditorFileEntry(
          path: 'lib/extra.txt',
          name: 'extra.txt',
          isDirectory: false,
        ),
      ),
      throwsUnsupportedError,
    );
    expect(
      () => result.pathMappings['extra.txt'] = 'lib/extra.txt',
      throwsUnsupportedError,
    );
  });
}

class _FakeSafFileManagerGateway
    implements SafFileManagerGateway, SafWorkspaceCopyWithNameGateway {
  _FakeSafFileManagerGateway(Map<String, _FakeNode> initialNodes)
      : _nodes = Map<String, _FakeNode>.of(initialNodes);

  static const rootUri = 'content://mobide/root';

  final Map<String, _FakeNode> _nodes;

  String _pathFor(String uri) {
    if (uri == rootUri) return '';
    final prefix = '$rootUri/';
    if (!uri.startsWith(prefix)) {
      throw StateError('Unexpected URI: $uri');
    }
    return uri.substring(prefix.length);
  }

  String _uriFor(String path) =>
      path.isEmpty ? rootUri : '$rootUri/$path';

  SafWorkspaceEntry _entry(String path) {
    final node = _nodes[path]!;
    final content = node.content;
    return SafWorkspaceEntry(
      uri: _uriFor(path),
      name: node.name,
      isDirectory: node.isDirectory,
      relativePath: path,
      length: content == null ? 0 : utf8.encode(content).length,
      lastModified: node.lastModified,
      mimeType: node.mimeType,
    );
  }

  void _requireDirectory(String path) {
    final node = _nodes[path];
    if (path.isNotEmpty &&
        (node == null || !node.isDirectory)) {
      throw StateError('Not a directory: $path');
    }
  }

  void _requireAvailable(String path) {
    if (_nodes.containsKey(path)) {
      throw StateError('Already exists: $path');
    }
  }

  List<String> _subtree(String path) {
    return _nodes.keys
        .where((candidate) =>
            candidate == path || candidate.startsWith('$path/'))
        .toList()
      ..sort((a, b) => a.length.compareTo(b.length));
  }

  String _join(String parent, String name) =>
      parent.isEmpty ? name : '$parent/$name';

  @override
  Future<List<SafWorkspaceEntry>> listChildren(
    String directoryUri,
  ) async {
    final parent = _pathFor(directoryUri);
    _requireDirectory(parent);

    final prefix = parent.isEmpty ? '' : '$parent/';
    final entries = <SafWorkspaceEntry>[];

    for (final path in _nodes.keys) {
      if (!path.startsWith(prefix) || path == parent) continue;
      final remainder = path.substring(prefix.length);
      if (remainder.contains('/')) continue;
      entries.add(_entry(path));
    }

    return entries;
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
    final path = _join(parent, name);
    _requireAvailable(path);
    _nodes[path] = _FakeNode.directory(name);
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
    final path = _join(parent, name);
    _requireAvailable(path);
    _nodes[path] = _FakeNode.file(name, content);
    return _entry(path);
  }

  @override
  Future<SafWorkspaceEntry> createFileBytes(
    String parentUri,
    String name,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) async {
    final parent = _pathFor(parentUri);
    _requireDirectory(parent);
    final path = _join(parent, name);
    _requireAvailable(path);
    _nodes[path] = _FakeNode.file(
      name,
      utf8.decode(bytes),
      mimeType: mimeType,
    );
    return _entry(path);
  }

  @override
  Future<SafWorkspaceEntry> rename(
    String uri,
    String newName,
  ) async {
    final oldPath = _pathFor(uri);
    final segments = oldPath.split('/');
    segments.removeLast();
    final parent = segments.join('/');
    final newPath = _join(parent, newName);
    _requireAvailable(newPath);

    final paths = _subtree(oldPath);
    final replacements = <String, _FakeNode>{};

    for (final path in paths) {
      final suffix = path.substring(oldPath.length);
      final target = '$newPath$suffix';
      final node = _nodes.remove(path)!;
      replacements[target] = node;
    }

    _nodes.addAll(replacements);
    _nodes[newPath]!.name = newName;
    return _entry(newPath);
  }

  @override
  Future<void> delete(String uri) async {
    final path = _pathFor(uri);
    if (!_nodes.containsKey(path)) {
      throw StateError('Missing item: $path');
    }
    for (final candidate in _subtree(path)) {
      _nodes.remove(candidate);
    }
  }

  @override
  Future<SafWorkspaceEntry> copy(
    String uri,
    String destinationDirectoryUri,
  ) async {
    final source = _pathFor(uri);
    final destinationDirectory = _pathFor(destinationDirectoryUri);
    _requireDirectory(destinationDirectory);

    final name = _nodes[source]!.name;
    final destination = _join(destinationDirectory, name);
    _requireAvailable(destination);

    for (final path in _subtree(source)) {
      final suffix = path.substring(source.length);
      final target = '$destination$suffix';
      final node = _nodes[path]!;
      _nodes[target] = node.copy();
    }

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
    _requireDirectory(destinationDirectory);

    final destination = _join(destinationDirectory, destinationName);
    _requireAvailable(destination);

    for (final path in _subtree(source)) {
      final suffix = path.substring(source.length);
      final target = '$destination$suffix';
      final node = _nodes[path]!;
      _nodes[target] = node.copy();
    }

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

    final name = _nodes[source]!.name;
    final destination = _join(destinationDirectory, name);
    _requireAvailable(destination);

    final paths = _subtree(source);
    final replacements = <String, _FakeNode>{};

    for (final path in paths) {
      final suffix = path.substring(source.length);
      replacements['$destination$suffix'] = _nodes.remove(path)!;
    }

    _nodes.addAll(replacements);
    return _entry(destination);
  }
}

class _FakeNode {
  _FakeNode.directory(this.name)
      : isDirectory = true,
        content = null,
        mimeType = null,
        lastModified = 0;

  _FakeNode.file(
    this.name,
    this.content, {
    this.mimeType = 'text/plain',
    this.lastModified = 0,
  }) : isDirectory = false;

  String name;
  final bool isDirectory;
  final String? content;
  final String? mimeType;
  final int lastModified;

  _FakeNode copy() {
    return isDirectory
        ? _FakeNode.directory(name)
        : _FakeNode.file(
            name,
            content!,
            mimeType: mimeType,
            lastModified: lastModified,
          );
  }
}
