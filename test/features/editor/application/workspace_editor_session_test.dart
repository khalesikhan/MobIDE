import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/editor/application/editor_file_operations.dart';
import 'package:mobide/features/editor/application/workspace_editor_session.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

void main() {
  late _MemoryFileSystem fileSystem;
  late _FakeEditorFileOperations fileOperations;
  late WorkspaceEditorSession session;

  setUp(() {
    fileSystem = _MemoryFileSystem({
      'lib/main.dart': 'void main() {}',
      'README.md': '# MobIDE',
    'lib/src/helper.dart': 'class Helper {}',
    });
    fileOperations = _FakeEditorFileOperations();
    session = WorkspaceEditorSession(
      workspace: EditorWorkspace(
        id: 'general-editor-test',
        rootPath: 'memory://workspace',
        fileSystem: fileSystem,
      ),
      fileOperations: fileOperations,
    );
  });

  tearDown(() {
    session.close(discardChanges: true);
  });

  test('opens, updates and saves a workspace document', () async {
    final original = await session.openFile('lib/main.dart');
    final changed = original.copyWith(
      text: 'void main() { print("MobIDE"); }',
      revision: original.revision + 1,
    );

    session.updateDocument('lib/main.dart', changed);

    expect(session.isDirty('lib/main.dart'), isTrue);

    await session.saveFile('lib/main.dart');

    expect(fileSystem.files['lib/main.dart'], changed.text);
    expect(session.isDirty('lib/main.dart'), isFalse);
  });

  test('save completes before a queued rename starts', () async {
    final original = await session.openFile('lib/main.dart');
    final changed = original.copyWith(
      text: 'void main() { /* saved before rename */ }',
      revision: original.revision + 1,
    );
    session.updateDocument('lib/main.dart', changed);

    final writeStarted = Completer<void>();
    final allowWrite = Completer<void>();
    fileSystem.writeStarted = writeStarted;
    fileSystem.allowWrite = allowWrite;

    final save = session.saveFile('lib/main.dart');
    await writeStarted.future;

    final rename = session.rename('lib/main.dart', 'app.dart');
    await Future<void>.delayed(Duration.zero);

    expect(fileOperations.renamedPaths, isEmpty);
    expect(fileSystem.files['lib/main.dart'], isNot(changed.text));
    expect(() => session.close(), throwsStateError);

    allowWrite.complete();
    await save;
    final renamed = await rename;

    expect(renamed.path, 'lib/app.dart');
    expect(fileSystem.files['lib/main.dart'], changed.text);
    expect(fileOperations.renamedPaths, ['lib/main.dart']);
    expect(session.openDocuments.isOpen('lib/app.dart'), isTrue);
    expect(session.isDirty('lib/app.dart'), isFalse);
  });

  test('close rejects while a save operation is pending', () async {
    final original = await session.openFile('lib/main.dart');
    final changed = original.copyWith(
      text: 'void main() { /* pending save */ }',
      revision: original.revision + 1,
    );
    session.updateDocument('lib/main.dart', changed);

    final writeStarted = Completer<void>();
    final allowWrite = Completer<void>();
    fileSystem.writeStarted = writeStarted;
    fileSystem.allowWrite = allowWrite;

    final save = session.saveFile('lib/main.dart');
    await writeStarted.future;

    expect(() => session.close(), throwsStateError);

    allowWrite.complete();
    await save;

    expect(session.isDirty('lib/main.dart'), isFalse);
    expect(() => session.close(), returnsNormally);
  });

  test('a failed file operation does not block the lifecycle queue', () async {
    fileOperations.nextRenameError = StateError('Intentional rename failure.');

    final rename = session.rename('README.md', 'NOTES.md');
    final delete = session.delete('lib/src/helper.dart');

    await expectLater(rename, throwsStateError);
    await delete;

    expect(fileOperations.deletedPaths, ['lib/src/helper.dart']);
    expect(() => session.close(), returnsNormally);
  });

  test('rename publishes path changes when no documents are open', () async {
    final changes = <Map<String, String>>[];
    final subscription = session.pathChanges.listen(changes.add);

    final renamed = await session.rename('README.md', 'NOTES.md');

    await subscription.cancel();

    expect(renamed.path, 'NOTES.md');
    expect(changes, [
      {'README.md': 'NOTES.md'},
    ]);
  });

  test('rename preserves document identity and dirty state', () async {
    final original = await session.openFile('lib/main.dart');
    final changed = original.copyWith(
      text: 'void main() { /* edited */ }',
      revision: original.revision + 1,
    );
    session.updateDocument('lib/main.dart', changed);

    final changes = <Map<String, String>>[];
    final subscription = session.pathChanges.listen(changes.add);

    final renamed = await session.rename('lib/main.dart', 'app.dart');

    await subscription.cancel();

    expect(renamed.path, 'lib/app.dart');
    expect(identical(session.openDocuments.get('lib/app.dart'), changed), isTrue);
    expect(session.isDirty('lib/app.dart'), isTrue);
    expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
    expect(changes, [
      {'lib/main.dart': 'lib/app.dart'},
    ]);
  });

  test('move preserves document identity and dirty state', () async {
    final original = await session.openFile('lib/main.dart');
    final changed = original.copyWith(
      text: 'void main() { print("edited"); }',
      revision: original.revision + 1,
    );
    session.updateDocument('lib/main.dart', changed);

    final changes = <Map<String, String>>[];
    final subscription = session.pathChanges.listen(changes.add);

    final moved = await session.move('lib/main.dart', 'assets');

    await subscription.cancel();

    expect(moved.path, 'assets/main.dart');
    expect(identical(session.openDocuments.get('assets/main.dart'), changed), isTrue);
    expect(session.isDirty('assets/main.dart'), isTrue);
    expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
    expect(changes, [
      {'lib/main.dart': 'assets/main.dart'},
    ]);
  });

  test('moveMany applies successful mappings from a partial result', () async {
    final first = await session.openFile('lib/main.dart');
    final changed = first.copyWith(
      text: 'void main() { /* pending */ }',
      revision: first.revision + 1,
    );
    session.updateDocument('lib/main.dart', changed);

    fileOperations.nextMoveManyResult = EditorFileMoveResult(
      movedEntries: const [
        EditorFileEntry(
          path: 'assets/main.dart',
          name: 'main.dart',
          isDirectory: false,
        ),
        EditorFileEntry(
          path: 'assets/README.md',
          name: 'README.md',
          isDirectory: false,
        ),
      ],
      pathMappings: const {
        'lib/main.dart': 'assets/main.dart',
        'README.md': 'assets/README.md',
      },
      error: StateError('A later item could not be moved.'),
    );

    final changes = <Map<String, String>>[];
    final subscription = session.pathChanges.listen(changes.add);

    final result = await session.moveMany(
      ['lib/main.dart', 'missing.dart'],
      'assets',
    );

    await subscription.cancel();

    expect(result.isComplete, isFalse);
    expect(identical(session.openDocuments.get('assets/main.dart'), changed), isTrue);
    expect(session.isDirty('assets/main.dart'), isTrue);
    expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
    expect(changes, [
      {
        'lib/main.dart': 'assets/main.dart',
        'README.md': 'assets/README.md',
      },
    ]);
  });

  test('delete rejects an entry with an open document', () async {
    await session.openFile('lib/main.dart');

    await expectLater(
      session.delete('lib/main.dart'),
      throwsStateError,
    );

    expect(fileOperations.deletedPaths, isEmpty);
    expect(session.openDocuments.isOpen('lib/main.dart'), isTrue);
    expect(await session.openFile('README.md'), isNotNull);
  });

  test('delete rejects a directory containing an open document', () async {
    await session.openFile('lib/src/helper.dart');

    await expectLater(
      session.delete('lib'),
      throwsStateError,
    );

    expect(fileOperations.deletedPaths, isEmpty);
    expect(session.openDocuments.isOpen('lib/src/helper.dart'), isTrue);
  });

  test('delete succeeds when the entry has no open documents', () async {
    await session.delete('README.md');

    expect(fileOperations.deletedPaths, ['README.md']);
  });

  test('listDirectory returns entries and an immutable snapshot', () async {
    fileOperations.directoryEntries.add(
      EditorFileEntry(
        path: 'lib/empty',
        name: 'empty',
        isDirectory: true,
      ),
    );

    final entries = await session.listDirectory('lib');

    expect(fileOperations.listedDirectories, ['lib']);
    expect(entries, hasLength(1));
    expect(entries.single.path, 'lib/empty');
    expect(entries.single.isDirectory, isTrue);
    expect(
      () => entries.add(
        EditorFileEntry(path: 'other', name: 'other', isDirectory: false),
      ),
      throwsUnsupportedError,
    );
  });

  test('listDirectory normalizes Windows separators', () async {
    await session.listDirectory(r'lib\src');

    expect(fileOperations.listedDirectories, ['lib/src']);
  });

  test('listDirectory maps an empty path to the workspace root', () async {
    await session.listDirectory('');

    expect(fileOperations.listedDirectories, ['']);
  });

  test('listDirectory rejects unsafe paths before delegation', () async {
    await expectLater(
      session.listDirectory('../outside'),
      throwsArgumentError,
    );

    expect(fileOperations.listedDirectories, isEmpty);
  });

  test('createDirectory records the parent and returns a directory entry',
      () async {
    final entry = await session.createDirectory('lib/src', 'new_folder');

    expect(fileOperations.createdDirectoryPaths, ['lib/src/new_folder']);
    expect(entry.path, 'lib/src/new_folder');
    expect(entry.isDirectory, isTrue);
  });

  test('createFile forwards its content unchanged', () async {
    const content = 'class NewFile {}';

    final entry = await session.createFile(
      'lib/src',
      'new_file.dart',
      content: content,
    );

    expect(fileOperations.createdFilePaths, ['lib/src/new_file.dart']);
    expect(fileOperations.createdFileContents, [content]);
    expect(entry.path, 'lib/src/new_file.dart');
    expect(entry.isDirectory, isFalse);
  });

  test('createFileFromDocument adopts the same clean document', () async {
    final document = EditorDocument(
      id: 'scratch-document',
      text: 'void main() { print("saved"); }',
      revision: 7,
    );

    final entry = await session.createFileFromDocument(
      'lib/src',
      'saved.dart',
      document,
    );

    expect(entry.path, 'lib/src/saved.dart');
    expect(fileOperations.createdFilePaths, ['lib/src/saved.dart']);
    expect(fileOperations.createdFileContents, [document.text]);
    expect(identical(session.openDocuments.get(entry.path), document), isTrue);
    expect(session.isDirty(entry.path), isFalse);
  });

  test('createFileFromDocument deletes the created file if adoption fails',
      () async {
    final existing = EditorDocument(
      id: 'duplicate-document-id',
      text: 'existing',
    );
    session.openDocuments.open('README.md', existing);

    final duplicate = EditorDocument(
      id: existing.id,
      text: 'new scratch content',
    );

    await expectLater(
      session.createFileFromDocument('', 'new.dart', duplicate),
      throwsStateError,
    );

    expect(fileOperations.createdFilePaths, ['new.dart']);
    expect(fileOperations.deletedPaths, ['new.dart']);
    expect(session.openDocuments.isOpen('new.dart'), isFalse);
    expect(session.openDocuments.get('README.md'), same(existing));
  });

  test('createFileFromDocument reports adoption and cleanup failures', () async {
    final existing = EditorDocument(
      id: 'duplicate-document-id',
      text: 'existing',
    );
    session.openDocuments.open('README.md', existing);
    fileOperations.nextDeleteError = StateError('cleanup failed');

    final duplicate = EditorDocument(
      id: existing.id,
      text: 'new scratch content',
    );

    await expectLater(
      session.createFileFromDocument('', 'new.dart', duplicate),
      throwsA(
        isA<WorkspaceFileCreationRecoveryException>()
            .having((error) => error.operationError, 'operationError', isA<StateError>())
            .having((error) => error.recoveryError, 'recoveryError', isA<StateError>()),
      ),
    );

    expect(fileOperations.createdFilePaths, ['new.dart']);
    expect(fileOperations.deletedPaths, ['new.dart']);
  });

  test('copy and moveMany forward paths through the session facade',
      () async {
    final copied = await session.copy('lib/main.dart', 'lib/src');

    expect(fileOperations.copiedSources, ['lib/main.dart']);
    expect(fileOperations.copiedDestinations, ['lib/src']);
    expect(copied.path, 'lib/src/main.dart');

    final moved = await session.moveMany(
      ['lib/main.dart', 'README.md'],
      'lib/src',
    );

    expect(fileOperations.lastMoveManySources, [
      'lib/main.dart',
      'README.md',
    ]);
    expect(fileOperations.lastMoveManyDestination, 'lib/src');
    expect(moved.movedEntries, hasLength(2));
  });

  test('failed close due to dirty documents keeps session and path stream active',
      () async {
    final original = await session.openFile('lib/main.dart');
    session.updateDocument(
      'lib/main.dart',
      original.copyWith(
        text: 'void main() { /* unsaved */ }',
        revision: original.revision + 1,
      ),
    );

    final changes = <Map<String, String>>[];
    final subscription = session.pathChanges.listen(changes.add);

    expect(
      () => session.close(),
      throwsStateError,
    );

    await session.rename('lib/main.dart', 'app.dart');

    expect(session.openDocuments.isOpen('lib/app.dart'), isTrue);
    expect(changes, [
      {'lib/main.dart': 'lib/app.dart'},
    ]);

    session.close(discardChanges: true);
    await subscription.cancel();

    expect(
      () => session.openFile('README.md'),
      throwsStateError,
    );
  });
}

class _MemoryFileSystem implements WorkspaceFileSystem {
  _MemoryFileSystem(this.files);

  final Map<String, String> files;
  Completer<void>? writeStarted;
  Completer<void>? allowWrite;

  @override
  Future<bool> exists(String relativePath) async =>
      files.containsKey(relativePath);

  @override
  Future<List<WorkspaceFile>> listFiles() async => files.keys
      .map((path) => WorkspaceFile(path: path))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  @override
  Future<String> readFile(String relativePath) async {
    final content = files[relativePath];
    if (content == null) {
      throw StateError('File not found: $relativePath');
    }
    return content;
  }

  @override
  Future<void> writeFile(String relativePath, String content) async {
    writeStarted?.complete();
    final gate = allowWrite;
    if (gate != null) await gate.future;
    files[relativePath] = content;
  }

  @override
  Future<bool> deleteFile(String relativePath) async =>
      files.remove(relativePath) != null;
}

class _FakeEditorFileOperations implements EditorFileOperations {
  EditorFileMoveResult? nextMoveManyResult;
  Object? nextRenameError;
  Object? nextDeleteError;
  final List<String> deletedPaths = [];
  final List<String> renamedPaths = [];

  final List<String> listedDirectories = [];
  final List<EditorFileEntry> directoryEntries = [];
  final List<String> createdDirectoryPaths = [];
  final List<String> createdFilePaths = [];
  final List<String> createdFileContents = [];
  final List<String> copiedSources = [];
  final List<String> copiedDestinations = [];
  List<String>? lastMoveManySources;
  String? lastMoveManyDestination;

  EditorFileEntry _entry(String path, {bool isDirectory = false}) {
    final name = path.split('/').last;
    return EditorFileEntry(
      path: path,
      name: name,
      isDirectory: isDirectory,
    );
  }

  @override
  Future<List<EditorFileEntry>> listDirectory([String path = '']) async {
    listedDirectories.add(path);
    return List<EditorFileEntry>.unmodifiable(directoryEntries);
  }

  @override
  Future<EditorFileEntry> createDirectory(
    String parentPath,
    String name,
  ) async {
    final path = _join(parentPath, name);
    createdDirectoryPaths.add(path);
    return _entry(path, isDirectory: true);
  }

  @override
  Future<EditorFileEntry> createFile(
    String parentPath,
    String name, {
    String content = '',
  }) async {
    final path = _join(parentPath, name);
    createdFilePaths.add(path);
    createdFileContents.add(content);
    return _entry(path);
  }

  @override
  Future<EditorFileEntry> rename(
    String path,
    String newName, {
    void Function(Map<String, String> pathMappings)? validatePathMappings,
  }) async {
    final destination = _join(
      path.contains('/') ? path.substring(0, path.lastIndexOf('/')) : '',
      newName,
    );
    final mappings = {path: destination};
    validatePathMappings?.call(mappings);
    final error = nextRenameError;
    nextRenameError = null;
    if (error != null) throw error;
    renamedPaths.add(path);
    return _entry(destination);
  }

  @override
  Future<EditorFileEntry> copy(
    String sourcePath,
    String destinationDirectoryPath,
  ) async {
    copiedSources.add(sourcePath);
    copiedDestinations.add(destinationDirectoryPath);
    return _entry(
      _join(destinationDirectoryPath, sourcePath.split('/').last),
    );
  }

  @override
  Future<EditorFileEntry> move(
    String sourcePath,
    String destinationDirectoryPath, {
    void Function(Map<String, String> pathMappings)? validatePathMappings,
  }) async {
    final destination =
        _join(destinationDirectoryPath, sourcePath.split('/').last);
    final mappings = {sourcePath: destination};
    validatePathMappings?.call(mappings);
    return _entry(destination);
  }

  @override
  Future<EditorFileMoveResult> moveMany(
    Iterable<String> sourcePaths,
    String destinationDirectoryPath, {
    void Function(Map<String, String> pathMappings)? validatePathMappings,
  }) async {
    final sources = sourcePaths.toList(growable: false);
    lastMoveManySources = sources;
    lastMoveManyDestination = destinationDirectoryPath;

    final result = nextMoveManyResult ??
        EditorFileMoveResult(
          movedEntries: sources
              .map(
                (path) => _entry(
                  _join(destinationDirectoryPath, path.split('/').last),
                ),
              )
              .toList(),
          pathMappings: {
            for (final path in sources)
              path: _join(destinationDirectoryPath, path.split('/').last),
          },
        );

    validatePathMappings?.call(result.pathMappings);
    return result;
  }

  @override
  Future<void> delete(String path) async {
    deletedPaths.add(path);
    final error = nextDeleteError;
    nextDeleteError = null;
    if (error != null) throw error;
  }

  String _join(String parent, String name) =>
      parent.isEmpty ? name : '$parent/$name';
}
