import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:test/test.dart';

void main() {
  group('WorkspaceFile', () {
    test('normalizes Windows separators', () {
      final file = WorkspaceFile(path: r'lib\src\main.dart');

      expect(file.path, 'lib/src/main.dart');
      expect(file.name, 'main.dart');
      expect(file.extension, 'dart');
    });

    test('handles files without extensions', () {
      final file = WorkspaceFile(path: 'README');

      expect(file.name, 'README');
      expect(file.extension, isEmpty);
    });

    test('rejects absolute paths', () {
      expect(
        () => WorkspaceFile(path: '/project/main.dart'),
        throwsArgumentError,
      );
    });

    test('rejects parent directory traversal', () {
      expect(
        () => WorkspaceFile(path: '../main.dart'),
        throwsArgumentError,
      );
    });

    test('rejects empty and invalid path segments', () {
      expect(
        () => WorkspaceFile(path: ''),
        throwsArgumentError,
      );

      expect(
        () => WorkspaceFile(path: 'lib//main.dart'),
        throwsArgumentError,
      );

      expect(
        () => WorkspaceFile(path: './main.dart'),
        throwsArgumentError,
      );
    });

    test('supports equality by normalized path', () {
      expect(
        WorkspaceFile(path: r'lib\main.dart'),
        WorkspaceFile(path: 'lib/main.dart'),
      );
    });
  });

  group('EditorWorkspace', () {
    late MemoryWorkspaceFileSystem fileSystem;
    late EditorWorkspace workspace;

    setUp(() {
      fileSystem = MemoryWorkspaceFileSystem(initialFiles: {
        'lib/z.dart': 'void z() {}',
        'lib/main.dart': 'void main() {}',
      });

      workspace = EditorWorkspace(
        id: 'test-project',
        rootPath: '/projects/test',
        fileSystem: fileSystem,
      );
    });

    test('memory file-system snapshots are independent and immutable',
        () async {
      final snapshot = await fileSystem.readSnapshot();

      await fileSystem.writeFile('lib/main.dart', 'void changed() {}');

      expect(snapshot['lib/main.dart'], 'void main() {}');
      expect(
        () => snapshot['lib/new.dart'] = 'void newFile() {}',
        throwsUnsupportedError,
      );
    });

    test('lists files in sorted immutable order', () async {
      final files = await workspace.listFiles();

      expect(
        files.map((file) => file.path).toList(),
        ['lib/main.dart', 'lib/z.dart'],
      );

      expect(
        () => files.add(WorkspaceFile(path: 'lib/new.dart')),
        throwsUnsupportedError,
      );
    });

    test('reads a file through the file system', () async {
      expect(
        await workspace.readFile(r'lib\main.dart'),
        'void main() {}',
      );
    });

    test('checks whether a file exists', () async {
      expect(await workspace.exists('lib/main.dart'), isTrue);
      expect(await workspace.exists('lib/missing.dart'), isFalse);
    });

    test('writes and reads a file', () async {
      await workspace.writeFile('lib/new.dart', 'void newFile() {}');

      expect(await workspace.exists('lib/new.dart'), isTrue);
      expect(
        await workspace.readFile('lib/new.dart'),
        'void newFile() {}',
      );
    });

    test('deletes a file', () async {
      expect(await workspace.deleteFile('lib/main.dart'), isTrue);
      expect(await workspace.exists('lib/main.dart'), isFalse);
      expect(await workspace.deleteFile('lib/main.dart'), isFalse);
    });

    test('rejects duplicate paths from the file system', () async {
      final duplicateFileSystem = _DuplicateWorkspaceFileSystem();

      final duplicateWorkspace = EditorWorkspace(
        id: 'duplicate-project',
        rootPath: '/projects/duplicate',
        fileSystem: duplicateFileSystem,
      );

      expect(
        duplicateWorkspace.listFiles(),
        throwsStateError,
      );
    });

    test('rejects empty workspace identity', () {
      expect(
        () => EditorWorkspace(
          id: ' ',
          rootPath: '/projects/test',
          fileSystem: fileSystem,
        ),
        throwsArgumentError,
      );
    });
  });

  group('OpenDocumentStore', () {
    late OpenDocumentStore store;

    setUp(() {
      store = OpenDocumentStore();
    });

    test('opens and retrieves a document', () {
      const document = EditorDocument(
        id: 'document-1',
        text: 'void main() {}',
      );

      store.open('lib/main.dart', document);

      expect(store.length, 1);
      expect(store.isOpen('lib/main.dart'), isTrue);
      expect(store.get('lib/main.dart'), same(document));
      expect(store.isDirty('lib/main.dart'), isFalse);
    });

    test('tracks unsaved content', () {
      const original = EditorDocument(
        id: 'document-1',
        text: 'void main() {}',
      );

      store.open('lib/main.dart', original);

      const updated = EditorDocument(
        id: 'document-1',
        text: 'void main() { print("MobIDE"); }',
        revision: 1,
      );

      store.update('lib/main.dart', updated);

      expect(store.isDirty('lib/main.dart'), isTrue);
      expect(store.get('lib/main.dart')?.text, contains('MobIDE'));
    });

    test('uses supplied saved text as dirty baseline', () {
      const document = EditorDocument(
        id: 'document-1',
        text: 'unsaved content',
        revision: 2,
      );

      store.open(
        'lib/main.dart',
        document,
        savedText: 'saved content',
      );

      expect(store.isDirty('lib/main.dart'), isTrue);
    });

    test('markSaved updates the dirty baseline', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(
          id: 'document-1',
          text: 'original',
        ),
      );

      store.update(
        'lib/main.dart',
        const EditorDocument(
          id: 'document-1',
          text: 'updated',
          revision: 1,
        ),
      );

      store.markSaved('lib/main.dart');

      expect(store.isDirty('lib/main.dart'), isFalse);
    });

    test('rejects opening duplicate paths', () {
      const document = EditorDocument(
        id: 'document-1',
        text: '',
      );

      store.open('lib/main.dart', document);

      expect(
        () => store.open('lib/main.dart', document),
        throwsStateError,
      );
    });

    test('rejects duplicate document IDs', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'same-id', text: ''),
      );

      expect(
        () => store.open(
          'lib/other.dart',
          const EditorDocument(id: 'same-id', text: ''),
        ),
        throwsStateError,
      );
    });

    test('rejects document ID changes during update', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'document-1', text: ''),
      );

      expect(
        () => store.update(
          'lib/main.dart',
          const EditorDocument(id: 'document-2', text: ''),
        ),
        throwsArgumentError,
      );
    });

    test('rejects decreasing revisions', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(
          id: 'document-1',
          text: 'one',
          revision: 3,
        ),
      );

      expect(
        () => store.update(
          'lib/main.dart',
          const EditorDocument(
            id: 'document-1',
            text: 'two',
            revision: 2,
          ),
        ),
        throwsStateError,
      );
    });

    test('closes document and removes its saved baseline', () {
      const document = EditorDocument(
        id: 'document-1',
        text: 'content',
      );

      store.open('lib/main.dart', document);

      expect(store.close('lib/main.dart'), same(document));
      expect(store.isOpen('lib/main.dart'), isFalse);
      expect(store.length, 0);
    });

    test('does not close a dirty document without confirmation', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'document-1', text: 'original'),
      );

      store.update(
        'lib/main.dart',
        const EditorDocument(
          id: 'document-1',
          text: 'modified',
          revision: 1,
        ),
      );

      expect(
        () => store.close('lib/main.dart'),
        throwsStateError,
      );

      expect(store.isOpen('lib/main.dart'), isTrue);
      expect(store.isDirty('lib/main.dart'), isTrue);
    });

    test('closes a dirty document when discard is explicit', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'document-1', text: 'original'),
      );

      store.update(
        'lib/main.dart',
        const EditorDocument(
          id: 'document-1',
          text: 'modified',
          revision: 1,
        ),
      );

      final closed = store.close(
        'lib/main.dart',
        discardChanges: true,
      );

      expect(closed?.text, 'modified');
      expect(store.isOpen('lib/main.dart'), isFalse);
    });

    test('moves a document and preserves its dirty state', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'document-1', text: 'original'),
      );
      store.update(
        'lib/main.dart',
        const EditorDocument(
          id: 'document-1',
          text: 'modified',
          revision: 1,
        ),
      );

      store.movePath('lib/main.dart', 'src/main.dart');

      expect(store.isOpen('lib/main.dart'), isFalse);
      expect(store.isOpen('src/main.dart'), isTrue);
      expect(store.get('src/main.dart')?.id, 'document-1');
      expect(store.get('src/main.dart')?.text, 'modified');
      expect(store.isDirty('src/main.dart'), isTrue);
    });

    test('preserves a clean document when moving its path', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'document-1', text: 'content'),
      );

      store.movePath('lib/main.dart', 'src/main.dart');

      expect(store.isOpen('src/main.dart'), isTrue);
      expect(store.isDirty('src/main.dart'), isFalse);
    });

    test('rejects moving onto another open document', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'document-1', text: 'one'),
      );
      store.open(
        'src/main.dart',
        const EditorDocument(id: 'document-2', text: 'two'),
      );

      expect(
        () => store.movePath('lib/main.dart', 'src/main.dart'),
        throwsStateError,
      );

      expect(store.isOpen('lib/main.dart'), isTrue);
      expect(store.isOpen('src/main.dart'), isTrue);
    });

    test('rejects moving a document that is not open', () {
      expect(
        () => store.movePath('lib/missing.dart', 'src/missing.dart'),
        throwsStateError,
      );
    });

    test('treats moving a document to the same path as a no-op', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'document-1', text: 'content'),
      );

      store.movePath('lib/main.dart', 'lib/main.dart');

      expect(store.isOpen('lib/main.dart'), isTrue);
      expect(store.get('lib/main.dart')?.id, 'document-1');
    });

    test('moves multiple documents and preserves their states', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'document-1', text: 'original'),
      );
      store.update(
        'lib/main.dart',
        const EditorDocument(
          id: 'document-1',
          text: 'modified',
          revision: 1,
        ),
      );
      store.open(
        'lib/helper.dart',
        const EditorDocument(id: 'document-2', text: 'helper'),
      );

      store.movePaths({
        'lib/main.dart': 'src/main.dart',
        'lib/helper.dart': 'src/helper.dart',
      });

      expect(store.isOpen('lib/main.dart'), isFalse);
      expect(store.isOpen('lib/helper.dart'), isFalse);
      expect(store.get('src/main.dart')?.text, 'modified');
      expect(store.get('src/main.dart')?.revision, 1);
      expect(store.isDirty('src/main.dart'), isTrue);
      expect(store.get('src/helper.dart')?.text, 'helper');
      expect(store.isDirty('src/helper.dart'), isFalse);
    });

    test('keeps all documents unchanged when a source is missing', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'document-1', text: 'content'),
      );

      expect(
        () => store.movePaths({
          'lib/main.dart': 'src/main.dart',
          'lib/missing.dart': 'src/missing.dart',
        }),
        throwsStateError,
      );

      expect(store.isOpen('lib/main.dart'), isTrue);
      expect(store.isOpen('src/main.dart'), isFalse);
    });

    test('rejects duplicate batch destinations', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'document-1', text: 'one'),
      );
      store.open(
        'lib/helper.dart',
        const EditorDocument(id: 'document-2', text: 'two'),
      );

      expect(
        () => store.movePaths({
          'lib/main.dart': 'src/shared.dart',
          'lib/helper.dart': 'src/shared.dart',
        }),
        throwsArgumentError,
      );

      expect(store.isOpen('lib/main.dart'), isTrue);
      expect(store.isOpen('lib/helper.dart'), isTrue);
      expect(store.isOpen('src/shared.dart'), isFalse);
    });

    test('rejects duplicate normalized batch sources', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'document-1', text: 'content'),
      );

      expect(
        () => store.movePaths({
          'lib/main.dart': 'src/main.dart',
          'lib//main.dart': 'src/other.dart',
        }),
        throwsArgumentError,
      );

      expect(store.isOpen('lib/main.dart'), isTrue);
      expect(store.isOpen('src/main.dart'), isFalse);
    });

    test('rejects batch destinations occupied by open documents', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'document-1', text: 'one'),
      );
      store.open(
        'src/main.dart',
        const EditorDocument(id: 'document-2', text: 'two'),
      );

      expect(
        () => store.movePaths({
          'lib/main.dart': 'src/main.dart',
        }),
        throwsStateError,
      );

      expect(store.isOpen('lib/main.dart'), isTrue);
      expect(store.isOpen('src/main.dart'), isTrue);
    });

    test('clear protects documents with unsaved changes', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'one', text: 'original'),
      );

      store.update(
        'lib/main.dart',
        const EditorDocument(
          id: 'one',
          text: 'modified',
          revision: 1,
        ),
      );

      expect(() => store.clear(), throwsStateError);
      expect(store.length, 1);
      expect(store.isDirty('lib/main.dart'), isTrue);
    });

    test('clear discards changes only when explicitly requested', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'one', text: 'original'),
      );

      store.update(
        'lib/main.dart',
        const EditorDocument(
          id: 'one',
          text: 'modified',
          revision: 1,
        ),
      );

      store.clear(discardChanges: true);

      expect(store.isEmpty, isTrue);
    });

    test('clear removes all open documents', () {
      store.open(
        'lib/main.dart',
        const EditorDocument(id: 'one', text: ''),
      );

      store.open(
        'lib/other.dart',
        const EditorDocument(id: 'two', text: ''),
      );

      store.clear();

      expect(store.isEmpty, isTrue);
      expect(store.documents, isEmpty);
    });

    test('rejects dirty checks for closed documents', () {
      expect(
        () => store.isDirty('lib/main.dart'),
        throwsStateError,
      );
    });
  });
}

class _DuplicateWorkspaceFileSystem implements WorkspaceFileSystem {
  @override
  Future<List<WorkspaceFile>> listFiles() async => [
        WorkspaceFile(path: 'lib/main.dart'),
        WorkspaceFile(path: 'lib/main.dart'),
      ];

  @override
  Future<bool> exists(String relativePath) async => false;

  @override
  Future<String> readFile(String relativePath) async => '';

  @override
  Future<void> writeFile(String relativePath, String content) async {}

  @override
  Future<bool> deleteFile(String relativePath) async => false;
}
