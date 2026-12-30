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
    expect(fileOperations.operationOrder, ['delete:new.dart']);
    expect(fileOperations.deletedPaths, isEmpty);
  });

  test('copyMany returns an error for every source when destination listing fails', () async {
    fileOperations.failListDirectoryPath = '';
    fileOperations.listDirectoryError = StateError('Destination unavailable');
    fileOperations.directoryEntriesByPath['first'] = [
      EditorFileEntry(
        path: 'first/a.dart',
        name: 'a.dart',
        isDirectory: false,
      ),
    ];
    fileOperations.directoryEntriesByPath['second'] = [
      EditorFileEntry(
        path: 'second/b.dart',
        name: 'b.dart',
        isDirectory: false,
      ),
    ];

    final result = await session.copyMany(
      ['first/a.dart', 'second/b.dart'],
      '',
    );

    expect(result.completedEntries, isEmpty);
    expect(result.errors.keys, {'first/a.dart', 'second/b.dart'});
    expect(fileOperations.copiedSources, isEmpty);
  });

  test('copyMany returns an empty result for an empty selection', () async {
    final result = await session.copyMany([], '');

    expect(result.isComplete, isTrue);
    expect(result.completedEntries, isEmpty);
    expect(result.errors, isEmpty);
    expect(fileOperations.listedDirectories, isEmpty);
    expect(fileOperations.copiedSources, isEmpty);
  });

  test('copyMany does not copy selected descendants twice', () async {
    fileOperations.directoryEntriesByPath[''] = [
      EditorFileEntry(
        path: 'project',
        name: 'project',
        isDirectory: true,
      ),
      EditorFileEntry(
        path: 'backup',
        name: 'backup',
        isDirectory: true,
      ),
    ];
    fileOperations.directoryEntriesByPath['backup'] = [];
    fileOperations.directoryEntriesByPath['project'] = [
      EditorFileEntry(
        path: 'project/lib',
        name: 'lib',
        isDirectory: true,
      ),
    ];
    fileOperations.directoryEntriesByPath['project/lib'] = [
      EditorFileEntry(
        path: 'project/lib/main.dart',
        name: 'main.dart',
        isDirectory: false,
      ),
    ];

    final result = await session.copyMany(
      ['project/lib/main.dart', 'project'],
      'backup',
    );

    expect(result.isComplete, isTrue);
    expect(result.completedEntries, hasLength(1));
    expect(result.completedEntries.single.name, 'project');
    expect(fileOperations.copiedSources, ['project']);
  });

  test('copyMany continues with selected descendant when parent copy fails', () async {
    fileOperations.directoryEntriesByPath[''] = [
      EditorFileEntry(
        path: 'project',
        name: 'project',
        isDirectory: true,
      ),
    ];
    fileOperations.directoryEntriesByPath['project'] = [
      EditorFileEntry(
        path: 'project/lib',
        name: 'lib',
        isDirectory: true,
      ),
    ];
    fileOperations.directoryEntriesByPath['project/lib'] = [
      EditorFileEntry(
        path: 'project/lib/main.dart',
        name: 'main.dart',
        isDirectory: false,
      ),
    ];
    fileOperations.copyErrors['project'] = StateError('Parent copy failed');

    final result = await session.copyMany(
      ['project', 'project/lib/main.dart'],
      '',
    );

    expect(result.completedEntries, hasLength(1));
    expect(result.completedEntries.single.name, 'main.dart');
    expect(result.errors.keys, {'project'});
    expect(
      fileOperations.copiedSources,
      ['project', 'project/lib/main.dart'],
    );
  });

  test('copyMany preserves successful copies when another source fails', () async {
    fileOperations.directoryEntriesByPath['first'] = [
      EditorFileEntry(
        path: 'first/one.dart',
        name: 'one.dart',
        isDirectory: false,
      ),
    ];
    fileOperations.directoryEntriesByPath['second'] = [
      EditorFileEntry(
        path: 'second/two.dart',
        name: 'two.dart',
        isDirectory: false,
      ),
    ];
    fileOperations.copyErrors['second/two.dart'] =
        StateError('Second copy failed');

    final result = await session.copyMany(
      ['first/one.dart', 'second/two.dart'],
      '',
    );

    expect(result.completedEntries, hasLength(1));
    expect(result.completedEntries.single.name, 'one.dart');
    expect(result.errors.keys, {'second/two.dart'});
    expect(
      fileOperations.copiedSources,
      ['first/one.dart', 'second/two.dart'],
    );
  });

  test('copyMany assigns unique names to duplicate file names', () async {
    fileOperations.directoryEntriesByPath[''] = [
      EditorFileEntry(
        path: 'screen.dart',
        name: 'screen.dart',
        isDirectory: false,
      ),
    ];
    fileOperations.directoryEntriesByPath['first'] = [
      EditorFileEntry(
        path: 'first/screen.dart',
        name: 'screen.dart',
        isDirectory: false,
      ),
    ];
    fileOperations.directoryEntriesByPath['second'] = [
      EditorFileEntry(
        path: 'second/screen.dart',
        name: 'screen.dart',
        isDirectory: false,
      ),
    ];

    final result = await session.copyMany(
      ['first/screen.dart', 'second/screen.dart'],
      '',
    );

    expect(result.isComplete, isTrue);
    expect(
      result.completedEntries.map((entry) => entry.name).toList(),
      ['screen_copy_01.dart', 'screen_copy_02.dart'],
    );
    expect(
      fileOperations.copiedAsNames,
      ['screen_copy_01.dart', 'screen_copy_02.dart'],
    );
  });

  test('copyMany skips existing automatic copy names', () async {
    fileOperations.directoryEntriesByPath[''] = [
      EditorFileEntry(
        path: 'screen.dart',
        name: 'screen.dart',
        isDirectory: false,
      ),
      EditorFileEntry(
        path: 'screen_copy_01.dart',
        name: 'screen_copy_01.dart',
        isDirectory: false,
      ),
    ];
    fileOperations.directoryEntriesByPath['first'] = [
      EditorFileEntry(
        path: 'first/screen.dart',
        name: 'screen.dart',
        isDirectory: false,
      ),
    ];

    final result = await session.copyMany(['first/screen.dart'], '');

    expect(result.isComplete, isTrue);
    expect(
      result.completedEntries.single.name,
      'screen_copy_02.dart',
    );
    expect(fileOperations.copiedAsNames, ['screen_copy_02.dart']);
  });

  test('copyMany assigns unique names to colliding folders', () async {
    fileOperations.directoryEntriesByPath[''] = [
      EditorFileEntry(path: 'assets', name: 'assets', isDirectory: true),
    ];
    fileOperations.directoryEntriesByPath['first'] = [
      EditorFileEntry(
        path: 'first/assets',
        name: 'assets',
        isDirectory: true,
      ),
    ];
    fileOperations.directoryEntriesByPath['second'] = [
      EditorFileEntry(
        path: 'second/assets',
        name: 'assets',
        isDirectory: true,
      ),
    ];

    final result = await session.copyMany(
      ['first/assets', 'second/assets'],
      '',
    );

    expect(result.isComplete, isTrue);
    expect(
      result.completedEntries.map((entry) => entry.name).toList(),
      ['assets_copy_01', 'assets_copy_02'],
    );
    expect(
      fileOperations.copiedAsNames,
      ['assets_copy_01', 'assets_copy_02'],
    );
  });


  test('renameMany preserves selection order and file extensions', () async {
    fileOperations.directoryEntriesByPath['second'] = [
      EditorFileEntry(path: 'second/two.dart', name: 'two.dart', isDirectory: false),
    ];
    fileOperations.directoryEntriesByPath['first'] = [
      EditorFileEntry(path: 'first/one.txt', name: 'one.txt', isDirectory: false),
    ];

    final result = await session.renameMany(
      ['second/two.dart', 'first/one.txt'],
      'screen',
    );

    expect(result.isComplete, isTrue);
    expect(
      result.completedEntries.map((entry) => entry.name).toList(),
      ['screen_01.dart', 'screen_02.txt'],
    );
    expect(
      fileOperations.renamedPaths,
      ['second/two.dart', 'first/one.txt'],
    );
  });

  test('renameMany processes selected parent before its descendant', () async {
    fileOperations.directoryEntriesByPath[''] = [
      EditorFileEntry(path: 'project', name: 'project', isDirectory: true),
    ];
    fileOperations.directoryEntriesByPath['project'] = [
      EditorFileEntry(path: 'project/lib', name: 'lib', isDirectory: true),
    ];

    final result = await session.renameMany(
      ['project/lib', 'project'],
      'folder',
    );

    expect(result.isComplete, isTrue);
    expect(result.completedEntries, hasLength(1));
    expect(result.completedEntries.single.path, 'folder_01');
    expect(fileOperations.renamedPaths, ['project']);
  });

  test('renameMany continues with descendant when parent rename fails', () async {
    fileOperations.directoryEntriesByPath[''] = [
      EditorFileEntry(path: 'project', name: 'project', isDirectory: true),
    ];
    fileOperations.directoryEntriesByPath['project'] = [
      EditorFileEntry(path: 'project/lib', name: 'lib', isDirectory: true),
    ];
    fileOperations.renameErrors['project'] = StateError('Parent rename failed');

    final result = await session.renameMany(
      ['project', 'project/lib'],
      'folder',
    );

    expect(result.completedEntries, hasLength(1));
    expect(result.completedEntries.single.path, 'project/folder_01');
    expect(result.errors.keys, {'project'});
    expect(
      fileOperations.renamedPaths,
      ['project/lib'],
    );
  });

  test('renameMany updates the path of an open document', () async {
    final original = await session.openFile('lib/main.dart');
    final changed = original.copyWith(
      text: 'void main() { /* edited */ }',
      revision: original.revision + 1,
    );
    session.updateDocument('lib/main.dart', changed);
    fileOperations.directoryEntriesByPath['lib'] = [
      EditorFileEntry(
        path: 'lib/main.dart',
        name: 'main.dart',
        isDirectory: false,
      ),
    ];

    final result = await session.renameMany(['lib/main.dart'], 'screen');

    expect(result.isComplete, isTrue);
    expect(result.pathMappings, {'lib/main.dart': 'lib/screen_01.dart'});
    expect(identical(session.openDocuments.get('lib/screen_01.dart'), changed), isTrue);
    expect(session.isDirty('lib/screen_01.dart'), isTrue);
    expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
  });

  test('deleteMany preserves successes when another selected item fails', () async {
    fileOperations.directoryEntriesByPath['first'] = [
      EditorFileEntry(path: 'first/one.dart', name: 'one.dart', isDirectory: false),
    ];
    fileOperations.directoryEntriesByPath['second'] = [
      EditorFileEntry(path: 'second/two.dart', name: 'two.dart', isDirectory: false),
    ];
    fileOperations.deleteErrors['second/two.dart'] = StateError('Delete failed');

    final result = await session.deleteMany(
      ['first/one.dart', 'second/two.dart'],
    );

    expect(result.completedEntries.map((entry) => entry.path), ['first/one.dart']);
    expect(result.errors.keys, {'second/two.dart'});
    expect(fileOperations.deletedPaths, ['first/one.dart']);
    expect(
      fileOperations.operationOrder,
      ['delete:first/one.dart', 'delete:second/two.dart'],
    );
  });

  test('deleteMany processes selected parent before descendant', () async {
    fileOperations.directoryEntriesByPath[''] = [
      EditorFileEntry(path: 'project', name: 'project', isDirectory: true),
    ];
    fileOperations.directoryEntriesByPath['project'] = [
      EditorFileEntry(path: 'project/lib', name: 'lib', isDirectory: true),
    ];

    final result = await session.deleteMany(
      ['project/lib', 'project'],
    );

    expect(result.isComplete, isTrue);
    expect(result.completedEntries.map((entry) => entry.path), ['project']);
    expect(fileOperations.deletedPaths, ['project']);
  });

  test('deleteMany continues with descendant when parent deletion fails', () async {
    fileOperations.directoryEntriesByPath[''] = [
      EditorFileEntry(path: 'project', name: 'project', isDirectory: true),
    ];
    fileOperations.directoryEntriesByPath['project'] = [
      EditorFileEntry(path: 'project/lib', name: 'lib', isDirectory: true),
    ];
    fileOperations.deleteErrors['project'] = StateError('Parent delete failed');

    final result = await session.deleteMany(
      ['project', 'project/lib'],
    );

    expect(result.completedEntries.map((entry) => entry.path), ['project/lib']);
    expect(result.errors.keys, {'project'});
    expect(fileOperations.deletedPaths, ['project/lib']);
  });

  test('deleteMany rejects a directory containing an open document', () async {
    await session.openFile('lib/src/helper.dart');
    fileOperations.directoryEntriesByPath[''] = [
      EditorFileEntry(path: 'lib', name: 'lib', isDirectory: true),
    ];

    final result = await session.deleteMany(['lib']);

    expect(result.completedEntries, isEmpty);
    expect(result.errors.keys, {'lib'});
    expect(fileOperations.deletedPaths, isEmpty);
  });


  test('deleteMany returns exact URIs for successfully deleted mixed entries', () async {
    fileOperations.directoryEntriesByPath[''] = [
      EditorFileEntry(path: 'README.md', name: 'README.md', isDirectory: false),
      EditorFileEntry(path: 'assets', name: 'assets', isDirectory: true),
    ];
    fileOperations.deletedUriByPath['assets'] =
        'content://provider/tree/root/document/assets';
    fileOperations.deletedUriByPath['README.md'] =
        'content://provider/tree/root/document/readme';

    final result = await session.deleteMany(['assets', 'README.md']);

    expect(result.isComplete, isTrue);
    expect(
      result.completedEntries.map((entry) => entry.path).toList(),
      ['assets', 'README.md'],
    );
    expect(result.deletedUris, {
      'assets': 'content://provider/tree/root/document/assets',
      'README.md': 'content://provider/tree/root/document/readme',
    });
    expect(fileOperations.deletedPaths, ['assets', 'README.md']);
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

class _FakeEditorFileOperations
    implements
        EditorFileOperations,
        EditorFileCopyWithName,
        EditorFileDeletionWithUri {
  EditorFileMoveResult? nextMoveManyResult;
  Object? nextRenameError;
  Object? nextDeleteError;
  final Map<String, Object> copyErrors = {};
  final Map<String, Object> renameErrors = {};
  final Map<String, Object> deleteErrors = {};
  final Map<String, String> deletedUriByPath = {};
  final List<String> operationOrder = [];
  final List<String> deletedPaths = [];
  final List<String> renamedPaths = [];

  final List<String> listedDirectories = [];
  String? failListDirectoryPath;
  Object? listDirectoryError;
  final List<EditorFileEntry> directoryEntries = [];
  final Map<String, List<EditorFileEntry>> directoryEntriesByPath = {};
  final List<String> copiedAsNames = [];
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
    if (path == failListDirectoryPath && listDirectoryError != null) {
      final error = listDirectoryError!;
      listDirectoryError = null;
      throw error;
    }
    return List<EditorFileEntry>.unmodifiable(
      directoryEntriesByPath[path] ?? directoryEntries,
    );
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
    operationOrder.add('rename:$path');
    final error = renameErrors.remove(path) ?? nextRenameError;
    nextRenameError = null;
    if (error != null) throw error;
    renamedPaths.add(path);
    return _entry(destination);
  }

  bool _isDirectorySource(String sourcePath) {
    final separator = sourcePath.lastIndexOf('/');
    final parent = separator < 0 ? '' : sourcePath.substring(0, separator);
    final entries = directoryEntriesByPath[parent] ?? directoryEntries;
    return entries.any(
      (entry) => entry.path == sourcePath && entry.isDirectory,
    );
  }

  void _registerCopiedEntry(EditorFileEntry copied, String destination) {
    directoryEntriesByPath.putIfAbsent(destination, () => []).add(copied);
  }

  @override
  Future<EditorFileEntry> copy(
    String sourcePath,
    String destinationDirectoryPath,
  ) async {
    copiedSources.add(sourcePath);
    copiedDestinations.add(destinationDirectoryPath);
    final error = copyErrors.remove(sourcePath);
    if (error != null) throw error;
    final copied = _entry(
      _join(destinationDirectoryPath, sourcePath.split('/').last),
      isDirectory: _isDirectorySource(sourcePath),
    );
    _registerCopiedEntry(copied, destinationDirectoryPath);
    return copied;
  }

  @override
  Future<EditorFileEntry> copyAs(
    String sourcePath,
    String destinationDirectoryPath,
    String destinationName,
  ) async {
    copiedSources.add(sourcePath);
    copiedDestinations.add(destinationDirectoryPath);
    copiedAsNames.add(destinationName);
    final error = copyErrors.remove(sourcePath);
    if (error != null) throw error;
    final copied = _entry(
      _join(destinationDirectoryPath, destinationName),
      isDirectory: _isDirectorySource(sourcePath),
    );
    _registerCopiedEntry(copied, destinationDirectoryPath);
    return copied;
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
    operationOrder.add('delete:$path');
    final error = deleteErrors.remove(path) ?? nextDeleteError;
    nextDeleteError = null;
    if (error != null) throw error;
    deletedPaths.add(path);
  }

  @override
  Future<String> deleteAndGetUri(String path) async {
    await delete(path);
    return deletedUriByPath[path] ?? 'memory://workspace/$path';
  }

  String _join(String parent, String name) =>
      parent.isEmpty ? name : '$parent/$name';
}
