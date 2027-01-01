import 'dart:typed_data';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/application/saf_project_session.dart';
import 'package:mobide/features/projects/application/saf_file_manager_service.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';
import 'package:mobide/features/projects/data/saf_project_repository.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

void main() {
  late _MemoryWorkspaceFileSystem fileSystem;
  late _MemorySafFileManagerGateway gateway;
  late SafProjectSession session;

  setUp(() {
    fileSystem = _MemoryWorkspaceFileSystem({
      'lib/main.dart': 'void main() {}',
      'README.md': '# MobIDE',
    });

    gateway = _MemorySafFileManagerGateway(
      files: fileSystem.files,
      directories: {'lib', 'assets'},
    );
    final fileManager = SafFileManagerService(
      rootUri: _MemorySafFileManagerGateway.rootUri,
      gateway: gateway,
    );

    session = SafProjectSession(
      fileManager: fileManager,
      project: SafProjectRecord(
        displayName: 'MobIDE',
        uri: 'content://mobide/project',
        lastOpenedAt: DateTime(2026),
        hasAccess: true,
      ),
      workspace: EditorWorkspace(
        id: 'test-workspace',
        rootPath: 'content://mobide/project',
        fileSystem: fileSystem,
      ),
    );
  });

  test('opens a persisted file and tracks its saved text', () async {
    final document = await session.openFile('lib/main.dart');

    expect(document.text, 'void main() {}');
    expect(session.openDocuments.isOpen('lib/main.dart'), isTrue);
    expect(session.isDirty('lib/main.dart'), isFalse);
  });

  test('reuses an already open document', () async {
    final first = await session.openFile('lib/main.dart');
    final second = await session.openFile('lib/main.dart');

    expect(identical(first, second), isTrue);
    expect(session.openDocuments.length, 1);
  });

  test('tracks edits and saves the latest document', () async {
    final document = await session.openFile('lib/main.dart');
    final updated = EditorDocument(
      id: document.id,
      text: 'void main() { print("MobIDE"); }',
      revision: document.revision + 1,
    );

    session.updateDocument('lib/main.dart', updated);

    expect(session.isDirty('lib/main.dart'), isTrue);

    await session.saveFile('lib/main.dart');

    expect(fileSystem.files['lib/main.dart'], updated.text);
    expect(session.isDirty('lib/main.dart'), isFalse);
  });

  test('refuses to close a dirty document unless changes are discarded',
      () async {
    final document = await session.openFile('lib/main.dart');

    session.updateDocument(
      'lib/main.dart',
      EditorDocument(
        id: document.id,
        text: 'changed',
        revision: document.revision + 1,
      ),
    );

    expect(
      () => session.closeFile('lib/main.dart'),
      throwsStateError,
    );

    expect(
      session.closeFile('lib/main.dart', discardChanges: true),
      isNotNull,
    );
    expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
  });

  test('lists workspace files through the session', () async {
    final files = await session.listFiles();

    expect(
      files.map((file) => file.path).toList(),
      ['README.md', 'lib/main.dart'],
    );
  });


  test('creates a Save As file and preserves the open document identity', () async {
    final original = await session.openFile('lib/main.dart');
    final changed = EditorDocument(
      id: original.id,
      text: 'void main() { print("Saved as"); }',
      revision: original.revision + 1,
    );
    session.updateDocument('lib/main.dart', changed);

    final created = await session.createFileFromDocument(
      'lib',
      'saved.dart',
      changed,
    );

    expect(created.path, 'lib/saved.dart');
    expect(fileSystem.files['lib/saved.dart'], changed.text);
    expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
    expect(
      identical(session.openDocuments.get('lib/saved.dart'), changed),
      isTrue,
    );
    expect(session.isDirty('lib/saved.dart'), isTrue);
  });

  test('deletes an entry and returns its exact SAF URI', () async {
    final uri = await session.deleteAndGetUri('README.md');

    expect(uri, '${_MemorySafFileManagerGateway.rootUri}README.md');
    expect(fileSystem.files.containsKey('README.md'), isFalse);
  });

  test('exposes shared batch file operations', () async {
    final copied = await session.copyMany([], '');
    final renamed = await session.renameMany([], 'renamed');
    final deleted = await session.deleteMany([]);

    expect(copied.isComplete, isTrue);
    expect(renamed.isComplete, isTrue);
    expect(deleted.isComplete, isTrue);
  });

  test('rename publishes path changes when no documents are open', () async {
    final changes = <Map<String, String>>[];
    final subscription = session.pathChanges.listen(changes.add);

    final renamed = await session.rename('README.md', 'NOTES.md');

    await subscription.cancel();
    expect(renamed.path, 'NOTES.md');
    expect(session.openDocuments.isEmpty, isTrue);
    expect(changes, [
      {'README.md': 'NOTES.md'},
    ]);
  });

  test('rename preserves the identity and state of an open document', () async {
    final original = await session.openFile('lib/main.dart');
    final changed = EditorDocument(
      id: original.id,
      text: 'void main() { /* edited */ }',
      revision: original.revision + 1,
    );
    session.updateDocument('lib/main.dart', changed);

    final changes = <Map<String, String>>[];
    final subscription = session.pathChanges.listen(changes.add);

    final renamed = await session.rename('lib/main.dart', 'app.dart');

    await subscription.cancel();

    expect(renamed.path, 'lib/app.dart');
    expect(fileSystem.files.containsKey('lib/app.dart'), isTrue);
    expect(fileSystem.files.containsKey('lib/main.dart'), isFalse);
    expect(identical(session.openDocuments.get('lib/app.dart'), changed), isTrue);
    expect(session.openDocuments.get('lib/app.dart')!.id, original.id);
    expect(session.isDirty('lib/app.dart'), isTrue);
    expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
    expect(changes, [
      {'lib/main.dart': 'lib/app.dart'},
    ]);
  });

  test('move preserves dirty state and document identity', () async {
    final original = await session.openFile('lib/main.dart');
    final changed = EditorDocument(
      id: original.id,
      text: 'void main() { print("edited"); }',
      revision: original.revision + 1,
    );
    session.updateDocument('lib/main.dart', changed);

    final changes = <Map<String, String>>[];
    final subscription = session.pathChanges.listen(changes.add);

    final moved = await session.move('lib/main.dart', 'assets');

    await subscription.cancel();

    expect(moved.path, 'assets/main.dart');
    expect(fileSystem.files.containsKey('assets/main.dart'), isTrue);
    expect(fileSystem.files.containsKey('lib/main.dart'), isFalse);
    expect(identical(session.openDocuments.get('assets/main.dart'), changed), isTrue);
    expect(session.openDocuments.get('assets/main.dart')!.id, original.id);
    expect(session.isDirty('assets/main.dart'), isTrue);
    expect(changes, [
      {'lib/main.dart': 'assets/main.dart'},
    ]);
  });

  test('renaming a directory updates paths of open descendant documents', () async {
    final original = await session.openFile('lib/main.dart');

    final renamed = await session.rename('lib', 'source');

    expect(renamed.path, 'source');
    expect(fileSystem.files.containsKey('source/main.dart'), isTrue);
    expect(fileSystem.files.containsKey('lib/main.dart'), isFalse);
    expect(identical(session.openDocuments.get('source/main.dart'), original), isTrue);
    expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
  });

  test('moving a directory updates paths of open descendant documents', () async {
    final original = await session.openFile('lib/main.dart');
    final changed = EditorDocument(
      id: original.id,
      text: 'void main() { /* moved */ }',
      revision: original.revision + 1,
    );
    session.updateDocument('lib/main.dart', changed);

    final changes = <Map<String, String>>[];
    final subscription = session.pathChanges.listen(changes.add);

    final moved = await session.move('lib', 'assets');

    await subscription.cancel();

    expect(moved.path, 'assets/lib');
    expect(fileSystem.files.containsKey('assets/lib/main.dart'), isTrue);
    expect(fileSystem.files.containsKey('lib/main.dart'), isFalse);
    expect(
      identical(session.openDocuments.get('assets/lib/main.dart'), changed),
      isTrue,
    );
    expect(session.openDocuments.get('assets/lib/main.dart')!.id, original.id);
    expect(session.isDirty('assets/lib/main.dart'), isTrue);
    expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
    expect(changes, [
      {
        'lib': 'assets/lib',
        'lib/main.dart': 'assets/lib/main.dart',
      },
    ]);
  });

  test('moveMany cleans up the copy when open-document validation fails', () async {
    final original = await session.openFile('lib/main.dart');
    const occupiedDestination = EditorDocument(
      id: 'occupied-destination',
      text: 'destination document',
    );
    session.openDocuments.open(
      'assets/main.dart',
      occupiedDestination,
    );

    final changes = <Map<String, String>>[];
    final subscription = session.pathChanges.listen(changes.add);

    final result = await session.moveMany(
      ['lib/main.dart'],
      'assets',
    );

    await subscription.cancel();

    expect(result.isComplete, isFalse);
    expect(result.error, isA<StateError>());
    expect(result.movedEntries, isEmpty);
    expect(result.pathMappings, isEmpty);

    expect(fileSystem.files['lib/main.dart'], 'void main() {}');
    expect(fileSystem.files.containsKey('assets/main.dart'), isFalse);

    expect(
      identical(session.openDocuments.get('lib/main.dart'), original),
      isTrue,
    );
    expect(
      identical(
        session.openDocuments.get('assets/main.dart'),
        occupiedDestination,
      ),
      isTrue,
    );
    expect(changes, isEmpty);
  });

  test('moveMany preserves open documents and publishes successful path mappings', () async {
    final original = await session.openFile('lib/main.dart');
    final changed = EditorDocument(
      id: original.id,
      text: 'void main() { /* batch moved */ }',
      revision: original.revision + 1,
    );
    session.updateDocument('lib/main.dart', changed);

    final changes = <Map<String, String>>[];
    final subscription = session.pathChanges.listen(changes.add);

    final result = await session.moveMany(
      ['README.md', 'lib/main.dart'],
      'assets',
    );

    await subscription.cancel();

    expect(result.error, isNull);
    expect(
      result.movedEntries.map((entry) => entry.path).toList(),
      ['assets/README.md', 'assets/main.dart'],
    );
    expect(fileSystem.files.containsKey('assets/README.md'), isTrue);
    expect(fileSystem.files.containsKey('assets/main.dart'), isTrue);
    expect(fileSystem.files.containsKey('README.md'), isFalse);
    expect(fileSystem.files.containsKey('lib/main.dart'), isFalse);
    expect(
      identical(session.openDocuments.get('assets/main.dart'), changed),
      isTrue,
    );
    expect(session.openDocuments.get('assets/main.dart')!.id, original.id);
    expect(session.isDirty('assets/main.dart'), isTrue);
    expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
    expect(changes, [
      {
        'README.md': 'assets/README.md',
        'lib/main.dart': 'assets/main.dart',
      },
    ]);
  });

  test('preserves binary file bytes and MIME when renaming its parent directory', () async {
    final manager = session.fileManager!;
    final originalBytes = Uint8List.fromList([0, 1, 127, 128, 255]);

    await manager.createFileBytes(
      'assets',
      'template.zip',
      originalBytes,
      mimeType: 'application/zip',
    );

    await manager.rename('assets', 'resources');

    final entries = await manager.listDirectory('resources');
    final renamedFile = entries.single;

    expect(renamedFile.name, 'template.zip');
    expect(renamedFile.relativePath, 'resources/template.zip');
    expect(renamedFile.length, originalBytes.length);
    expect(renamedFile.mimeType, 'application/zip');
    expect(
      (await manager.getProperties('resources/template.zip')).uri,
      renamedFile.uri,
    );
    await expectLater(
      manager.getProperties('assets/template.zip'),
      throwsA(isA<StateError>()),
    );

    expect(
      gateway.binaryFiles['resources/template.zip'],
      orderedEquals(originalBytes),
    );
    expect(gateway.binaryFiles.containsKey('assets/template.zip'), isFalse);
    expect(
      gateway.binaryMimeTypes['resources/template.zip'],
      'application/zip',
    );
  });

  test('does not open a document when the session closes during read',
      () async {
    final completer = Completer<String>();
    fileSystem.readFileCompleter = completer;

    final opening = session.openFile('lib/main.dart');

    session.close(discardChanges: true);
    completer.complete('void main() {}');

    await expectLater(opening, throwsStateError);
    expect(session.openDocuments.isEmpty, isTrue);
  });

  test('rejects operations after the session closes', () async {
    session.close(discardChanges: true);

    expect(
      () => session.updateDocument(
        'lib/main.dart',
        EditorDocument(id: 'closed', text: 'closed'),
      ),
      throwsStateError,
    );

    await expectLater(session.listFiles(), throwsStateError);
    await expectLater(session.openFile('lib/main.dart'), throwsStateError);
    await expectLater(session.saveFile('lib/main.dart'), throwsStateError);
  });

  test('closing an already closed session is safe', () {
    session.close(discardChanges: true);

    expect(() => session.close(), returnsNormally);
    expect(session.openDocuments.isEmpty, isTrue);
  });

  test('closes the path changes stream when the session closes', () async {
    final streamDone = expectLater(session.pathChanges, emitsDone);

    session.close();

    await streamDone;
  });

  test('close protects unsaved documents by default', () async {
    final document = await session.openFile('README.md');

    session.updateDocument(
      'README.md',
      EditorDocument(
        id: document.id,
        text: 'unsaved',
        revision: document.revision + 1,
      ),
    );

    expect(() => session.close(), throwsStateError);
    expect(session.openDocuments.isOpen('README.md'), isTrue);

    session.close(discardChanges: true);
    expect(session.openDocuments.isEmpty, isTrue);
  });
}

class _MemoryWorkspaceFileSystem implements WorkspaceFileSystem {
  _MemoryWorkspaceFileSystem(Map<String, String> initialFiles)
      : files = Map<String, String>.of(initialFiles);

  final Map<String, String> files;

  @override
  Future<List<WorkspaceFile>> listFiles() async {
    return files.keys.map((path) => WorkspaceFile(path: path)).toList();
  }

  @override
  Future<bool> exists(String relativePath) async {
    return files.containsKey(relativePath);
  }

  Completer<String>? readFileCompleter;

  @override
  Future<String> readFile(String relativePath) async {
    final completer = readFileCompleter;
    if (completer != null) {
      readFileCompleter = null;
      return completer.future;
    }

    final content = files[relativePath];
    if (content == null) {
      throw StateError('File not found: $relativePath');
    }
    return content;
  }

  @override
  Future<void> writeFile(String relativePath, String content) async {
    files[relativePath] = content;
  }

  @override
  Future<bool> deleteFile(String relativePath) async {
    return files.remove(relativePath) != null;
  }
}


class _MemorySafFileManagerGateway
    implements SafFileManagerGateway, SafWorkspaceCopyWithNameGateway {
  _MemorySafFileManagerGateway({
    required this.files,
    required this.directories,
  });

  static const rootUri = 'content://mobide/project/';
  final Map<String, String> files;
  final Set<String> directories;

  final Map<String, Uint8List> binaryFiles = {};
  final Map<String, String> binaryMimeTypes = {};

  String _path(String uri) {
    if (!uri.startsWith(rootUri)) {
      throw ArgumentError.value(uri, 'uri');
    }
    return uri.substring(rootUri.length);
  }

  String _uri(String path) => '$rootUri$path';

  String _parent(String path) {
    final index = path.lastIndexOf('/');
    return index < 0 ? '' : path.substring(0, index);
  }

  String _name(String path) => path.split('/').last;

  Set<String> _allPaths() => {
        ...directories,
        ...files.keys,
        ...binaryFiles.keys,
      };

  SafWorkspaceEntry _entry(String path) {
    final isDirectory = directories.contains(path);
    final isBinary = binaryFiles.containsKey(path);

    if (!isDirectory && !files.containsKey(path) && !isBinary) {
      throw StateError('Missing fake item: $path');
    }

    return SafWorkspaceEntry(
      uri: _uri(path),
      name: _name(path),
      isDirectory: isDirectory,
      relativePath: path,
      length: isDirectory
          ? 0
          : isBinary
              ? binaryFiles[path]!.length
              : files[path]!.length,
      mimeType: isBinary ? binaryMimeTypes[path] : null,
    );
  }

  List<String> _subtree(String path) {
    final prefix = '$path/';
    return _allPaths()
        .where((candidate) =>
            candidate == path || candidate.startsWith(prefix))
        .toList()
      ..sort((a, b) => a.length.compareTo(b.length));
  }

  @override
  Future<List<SafWorkspaceEntry>> listChildren(String directoryUri) async {
    final parent = _path(directoryUri);
    final children = _allPaths()
        .where((path) => path.isNotEmpty && _parent(path) == parent)
        .toList()
      ..sort();
    return children.map(_entry).toList();
  }

  @override
  Future<SafWorkspaceEntry?> stat(String uri) async {
    final path = _path(uri);
    return _allPaths().contains(path) ? _entry(path) : null;
  }

  @override
  Future<SafWorkspaceEntry> createDirectory(
    String parentUri,
    String name,
  ) async {
    final parent = _path(parentUri);
    final path = parent.isEmpty ? name : '$parent/$name';
    if (_allPaths().contains(path)) {
      throw StateError('Already exists: $path');
    }
    directories.add(path);
    return _entry(path);
  }

  @override
  Future<SafWorkspaceEntry> createFile(
    String parentUri,
    String name,
    String content,
  ) async {
    final parent = _path(parentUri);
    final path = parent.isEmpty ? name : '$parent/$name';
    if (_allPaths().contains(path)) {
      throw StateError('Already exists: $path');
    }
    files[path] = content;
    return _entry(path);
  }

  @override
  Future<SafWorkspaceEntry> createFileBytes(
    String parentUri,
    String name,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) async {
    final parent = _path(parentUri);
    final path = parent.isEmpty ? name : '$parent/$name';
    if (_allPaths().contains(path)) {
      throw StateError('Already exists: $path');
    }

    binaryFiles[path] = Uint8List.fromList(bytes);
    binaryMimeTypes[path] = mimeType;
    return _entry(path);
  }

  @override
  Future<SafWorkspaceEntry> rename(String uri, String newName) async {
    final source = _path(uri);
    final parent = _parent(source);
    final destination =
        parent.isEmpty ? newName : '$parent/$newName';

    if (_allPaths().contains(destination)) {
      throw StateError('Already exists: $destination');
    }

    final paths = _subtree(source);
    final textContents = {
      for (final path in paths)
        if (files.containsKey(path)) path: files[path]!,
    };
    final binaryContents = {
      for (final path in paths)
        if (binaryFiles.containsKey(path))
          path: Uint8List.fromList(binaryFiles[path]!),
    };
    final mimeTypes = {
      for (final path in paths)
        if (binaryMimeTypes.containsKey(path))
          path: binaryMimeTypes[path]!,
    };
    final directoryPaths = paths.where(directories.contains).toList();

    for (final path in paths) {
      files.remove(path);
      binaryFiles.remove(path);
      binaryMimeTypes.remove(path);
      directories.remove(path);
    }

    for (final path in directoryPaths) {
      directories.add('$destination${path.substring(source.length)}');
    }
    for (final entry in textContents.entries) {
      files['$destination${entry.key.substring(source.length)}'] =
          entry.value;
    }
    for (final entry in binaryContents.entries) {
      final newPath = '$destination${entry.key.substring(source.length)}';
      binaryFiles[newPath] = entry.value;
      binaryMimeTypes[newPath] = mimeTypes[entry.key]!;
    }

    return _entry(destination);
  }

  @override
  Future<void> delete(String uri) async {
    final path = _path(uri);
    for (final item in _subtree(path)) {
      files.remove(item);
      binaryFiles.remove(item);
      binaryMimeTypes.remove(item);
      directories.remove(item);
    }
  }

  @override
  Future<SafWorkspaceEntry> copy(
    String uri,
    String destinationDirectoryUri,
  ) async {
    final source = _path(uri);
    final parent = _path(destinationDirectoryUri);
    final destination =
        parent.isEmpty ? _name(source) : '$parent/${_name(source)}';

    if (_allPaths().contains(destination)) {
      throw StateError('Already exists: $destination');
    }

    final paths = _subtree(source);
    final textContents = {
      for (final path in paths)
        if (files.containsKey(path)) path: files[path]!,
    };
    final binaryContents = {
      for (final path in paths)
        if (binaryFiles.containsKey(path))
          path: Uint8List.fromList(binaryFiles[path]!),
    };
    final mimeTypes = {
      for (final path in paths)
        if (binaryMimeTypes.containsKey(path))
          path: binaryMimeTypes[path]!,
    };
    final directoryPaths = paths.where(directories.contains).toList();

    for (final path in directoryPaths) {
      directories.add('$destination${path.substring(source.length)}');
    }
    for (final entry in textContents.entries) {
      files['$destination${entry.key.substring(source.length)}'] =
          entry.value;
    }
    for (final entry in binaryContents.entries) {
      final newPath = '$destination${entry.key.substring(source.length)}';
      binaryFiles[newPath] = entry.value;
      binaryMimeTypes[newPath] = mimeTypes[entry.key]!;
    }

    return _entry(destination);
  }

  @override
  Future<SafWorkspaceEntry> copyAs(
    String uri,
    String destinationDirectoryUri,
    String destinationName,
  ) async {
    final source = _path(uri);
    final parent = _path(destinationDirectoryUri);
    final destination =
        parent.isEmpty ? destinationName : '$parent/$destinationName';

    if (_allPaths().contains(destination)) {
      throw StateError('Already exists: $destination');
    }

    final paths = _subtree(source);
    final textContents = {
      for (final path in paths)
        if (files.containsKey(path)) path: files[path]!,
    };
    final binaryContents = {
      for (final path in paths)
        if (binaryFiles.containsKey(path))
          path: Uint8List.fromList(binaryFiles[path]!),
    };
    final mimeTypes = {
      for (final path in paths)
        if (binaryMimeTypes.containsKey(path))
          path: binaryMimeTypes[path]!,
    };
    final directoryPaths = paths.where(directories.contains).toList();

    for (final path in directoryPaths) {
      directories.add('$destination${path.substring(source.length)}');
    }
    for (final entry in textContents.entries) {
      files['$destination${entry.key.substring(source.length)}'] =
          entry.value;
    }
    for (final entry in binaryContents.entries) {
      final newPath = '$destination${entry.key.substring(source.length)}';
      binaryFiles[newPath] = entry.value;
      binaryMimeTypes[newPath] = mimeTypes[entry.key]!;
    }

    return _entry(destination);
  }

  @override
  Future<SafWorkspaceEntry> move(
    String uri,
    String destinationDirectoryUri,
  ) async {
    final source = _path(uri);
    final parent = _path(destinationDirectoryUri);
    final destination =
        parent.isEmpty ? _name(source) : '$parent/${_name(source)}';

    if (_allPaths().contains(destination)) {
      throw StateError('Already exists: $destination');
    }

    final paths = _subtree(source);
    final textContents = {
      for (final path in paths)
        if (files.containsKey(path)) path: files[path]!,
    };
    final binaryContents = {
      for (final path in paths)
        if (binaryFiles.containsKey(path))
          path: Uint8List.fromList(binaryFiles[path]!),
    };
    final mimeTypes = {
      for (final path in paths)
        if (binaryMimeTypes.containsKey(path))
          path: binaryMimeTypes[path]!,
    };
    final directoryPaths = paths.where(directories.contains).toList();

    for (final path in paths) {
      files.remove(path);
      binaryFiles.remove(path);
      binaryMimeTypes.remove(path);
      directories.remove(path);
    }

    for (final path in directoryPaths) {
      directories.add('$destination${path.substring(source.length)}');
    }
    for (final entry in textContents.entries) {
      files['$destination${entry.key.substring(source.length)}'] =
          entry.value;
    }
    for (final entry in binaryContents.entries) {
      final newPath = '$destination${entry.key.substring(source.length)}';
      binaryFiles[newPath] = entry.value;
      binaryMimeTypes[newPath] = mimeTypes[entry.key]!;
    }

    return _entry(destination);
  }
}
