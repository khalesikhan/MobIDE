import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:test/test.dart';

void main() {
  group('WorkspaceSnapshot', () {
    late MemoryWorkspaceFileSystem fileSystem;
    late EditorWorkspace workspace;
    late OpenDocumentStore openDocuments;

    setUp(() {
      fileSystem = MemoryWorkspaceFileSystem(
        initialFiles: {
          'lib/z.dart': 'void z() {}',
          'lib/main.dart': 'void main() {}',
        },
      );
      workspace = EditorWorkspace(
        id: 'test-project',
        rootPath: '/projects/test',
        fileSystem: fileSystem,
      );
      openDocuments = OpenDocumentStore();
    });

    test('supports file systems without snapshot capability', () async {
      final legacyFileSystem = _LegacyWorkspaceFileSystem({
        'lib/main.dart': 'void main() {}',
      });
      final legacyWorkspace = EditorWorkspace(
        id: 'legacy-project',
        rootPath: '/projects/legacy',
        fileSystem: legacyFileSystem,
      );

      final snapshot = await WorkspaceSnapshot.capture(
        workspace: legacyWorkspace,
        openDocuments: openDocuments,
      );

      expect(snapshot.readFile('lib/main.dart'), 'void main() {}');
      expect(legacyFileSystem.listFilesCalls, 1);
      expect(legacyFileSystem.readFileCalls, 1);
    });

    test('captures persisted files in sorted order', () async {
      final snapshot = await WorkspaceSnapshot.capture(
        workspace: workspace,
        openDocuments: openDocuments,
      );

      expect(snapshot.workspaceId, 'test-project');
      expect(snapshot.rootPath, '/projects/test');
      expect(
        snapshot.files.map((file) => file.path).toList(),
        ['lib/main.dart', 'lib/z.dart'],
      );
      expect(snapshot.readFile('lib/main.dart'), 'void main() {}');
      expect(snapshot.readFile('lib/z.dart'), 'void z() {}');
      expect(snapshot.containsFile(r'lib\main.dart'), isTrue);
      expect(snapshot.containsFile('lib/missing.dart'), isFalse);
    });

    test('open document content overrides persisted content', () async {
      openDocuments.open(
        'lib/main.dart',
        const EditorDocument(
          id: 'main-document',
          text: 'void main() { print("unsaved"); }',
          revision: 1,
        ),
        savedText: 'void main() {}',
      );

      final snapshot = await WorkspaceSnapshot.capture(
        workspace: workspace,
        openDocuments: openDocuments,
      );

      expect(
        snapshot.readFile('lib/main.dart'),
        'void main() { print("unsaved"); }',
      );
      expect(openDocuments.isDirty('lib/main.dart'), isTrue);
    });

    test('includes a new unsaved document not present on disk', () async {
      openDocuments.open(
        'lib/new_file.dart',
        const EditorDocument(
          id: 'new-document',
          text: 'class NewFile {}',
        ),
      );

      final snapshot = await WorkspaceSnapshot.capture(
        workspace: workspace,
        openDocuments: openDocuments,
      );

      expect(snapshot.containsFile('lib/new_file.dart'), isTrue);
      expect(snapshot.readFile('lib/new_file.dart'), 'class NewFile {}');
      expect(
        snapshot.files.map((file) => file.path).toList(),
        ['lib/main.dart', 'lib/new_file.dart', 'lib/z.dart'],
      );
    });

    test('retains an open document after its persisted file is deleted',
        () async {
      openDocuments.open(
        'lib/main.dart',
        const EditorDocument(
          id: 'main-document',
          text: 'void main() { /* still open */ }',
          revision: 1,
        ),
        savedText: 'void main() {}',
      );
      await workspace.deleteFile('lib/main.dart');

      final snapshot = await WorkspaceSnapshot.capture(
        workspace: workspace,
        openDocuments: openDocuments,
      );

      expect(snapshot.containsFile('lib/main.dart'), isTrue);
      expect(
        snapshot.readFile('lib/main.dart'),
        'void main() { /* still open */ }',
      );
    });

    test('exposes immutable files and contents', () async {
      final snapshot = await WorkspaceSnapshot.capture(
        workspace: workspace,
        openDocuments: openDocuments,
      );

      expect(
        () => snapshot.files.add(WorkspaceFile(path: 'lib/new.dart')),
        throwsUnsupportedError,
      );
      expect(
        () => snapshot.contents['lib/new.dart'] = 'new content',
        throwsUnsupportedError,
      );
    });

    test('remains unchanged after workspace and open documents change',
        () async {
      openDocuments.open(
        'lib/main.dart',
        const EditorDocument(
          id: 'main-document',
          text: 'void main() { print("before"); }',
          revision: 1,
        ),
      );

      final snapshot = await WorkspaceSnapshot.capture(
        workspace: workspace,
        openDocuments: openDocuments,
      );

      await workspace.writeFile('lib/main.dart', 'changed on disk');
      await workspace.deleteFile('lib/z.dart');
      openDocuments.update(
        'lib/main.dart',
        const EditorDocument(
          id: 'main-document',
          text: 'void main() { print("after"); }',
          revision: 2,
        ),
      );
      openDocuments.open(
        'lib/added.dart',
        const EditorDocument(
          id: 'added-document',
          text: 'added later',
        ),
      );

      expect(
        snapshot.readFile('lib/main.dart'),
        'void main() { print("before"); }',
      );
      expect(snapshot.readFile('lib/z.dart'), 'void z() {}');
      expect(snapshot.containsFile('lib/added.dart'), isFalse);
    });

    test('uses the supplied capture time', () async {
      final captureTime = DateTime.utc(2026, 12, 10, 12);
      final snapshot = await WorkspaceSnapshot.capture(
        workspace: workspace,
        openDocuments: openDocuments,
        capturedAt: captureTime,
      );

      expect(snapshot.capturedAt, same(captureTime));
    });

    test('normalizes Windows paths when reading and checking files', () async {
      final snapshot = await WorkspaceSnapshot.capture(
        workspace: workspace,
        openDocuments: openDocuments,
      );

      expect(snapshot.readFile(r'lib\main.dart'), 'void main() {}');
      expect(snapshot.containsFile(r'lib\z.dart'), isTrue);
    });

    test('rejects invalid paths', () async {
      final snapshot = await WorkspaceSnapshot.capture(
        workspace: workspace,
        openDocuments: openDocuments,
      );

      expect(
        () => snapshot.containsFile('../outside.dart'),
        throwsArgumentError,
      );
      expect(
        () => snapshot.readFile('/outside.dart'),
        throwsArgumentError,
      );
    });

    test('rejects a document nested beneath a persisted file', () async {
      openDocuments.open(
        'lib/main.dart/child.dart',
        const EditorDocument(
          id: 'nested-document',
          text: 'void child() {}',
        ),
      );

      await expectLater(
        WorkspaceSnapshot.capture(
          workspace: workspace,
          openDocuments: openDocuments,
        ),
        throwsArgumentError,
      );
    });

    test('rejects a persisted file nested beneath an open document', () async {
      await workspace.writeFile(
        'lib/new.dart/child.dart',
        'void child() {}',
      );

      openDocuments.open(
        'lib/new.dart',
        const EditorDocument(
          id: 'parent-document',
          text: 'class Parent {}',
        ),
      );

      await expectLater(
        WorkspaceSnapshot.capture(
          workspace: workspace,
          openDocuments: openDocuments,
        ),
        throwsArgumentError,
      );
    });

    test('throws when reading a file absent from the snapshot', () async {
      final snapshot = await WorkspaceSnapshot.capture(
        workspace: workspace,
        openDocuments: openDocuments,
      );

      expect(
        () => snapshot.readFile('lib/missing.dart'),
        throwsStateError,
      );
    });
  });
}

class _LegacyWorkspaceFileSystem implements WorkspaceFileSystem {
  _LegacyWorkspaceFileSystem(Map<String, String> files)
      : _delegate = MemoryWorkspaceFileSystem(initialFiles: files);

  final MemoryWorkspaceFileSystem _delegate;

  int listFilesCalls = 0;
  int readFileCalls = 0;

  @override
  Future<List<WorkspaceFile>> listFiles() {
    listFilesCalls++;
    return _delegate.listFiles();
  }

  @override
  Future<bool> exists(String relativePath) {
    return _delegate.exists(relativePath);
  }

  @override
  Future<String> readFile(String relativePath) {
    readFileCalls++;
    return _delegate.readFile(relativePath);
  }

  @override
  Future<void> writeFile(String relativePath, String content) {
    return _delegate.writeFile(relativePath, content);
  }

  @override
  Future<bool> deleteFile(String relativePath) {
    return _delegate.deleteFile(relativePath);
  }
}
