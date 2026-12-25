import 'dart:async';

import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:test/test.dart';

void main() {
  group('WorkspaceDocumentSession', () {
    late MemoryWorkspaceFileSystem fileSystem;
    late EditorWorkspace workspace;
    late WorkspaceDocumentSession session;

    setUp(() {
      fileSystem = MemoryWorkspaceFileSystem(
        initialFiles: {
          'lib/main.dart': 'void main() {}',
          'README.md': '# MobIDE',
        },
      );

      workspace = EditorWorkspace(
        id: 'test-workspace',
        rootPath: '/workspaces/test',
        fileSystem: fileSystem,
      );

      session = WorkspaceDocumentSession(workspace: workspace);
    });

    test('lists files through the workspace', () async {
      final files = await session.listFiles();

      expect(
        files.map((file) => file.path).toList(),
        ['README.md', 'lib/main.dart'],
      );
    });

    test('opens a file and records its saved baseline', () async {
      final document = await session.openFile('lib/main.dart');

      expect(document.id, 'test-workspace:lib/main.dart');
      expect(document.text, 'void main() {}');
      expect(session.openDocuments.get('lib/main.dart'), same(document));
      expect(session.isDirty('lib/main.dart'), isFalse);
    });

    test('reuses an open document instead of discarding its edits', () async {
      final original = await session.openFile('lib/main.dart');
      final edited = original.copyWith(
        text: 'void main() { print("edited"); }',
        revision: 1,
      );

      session.updateDocument('lib/main.dart', edited);

      final reopened = await session.openFile('lib/main.dart');

      expect(reopened, same(edited));
      expect(session.isDirty('lib/main.dart'), isTrue);
    });

    test('tracks document updates as unsaved changes', () async {
      final original = await session.openFile('lib/main.dart');

      session.updateDocument(
        'lib/main.dart',
        original.copyWith(
          text: 'void main() { print("MobIDE"); }',
          revision: 1,
        ),
      );

      expect(session.isDirty('lib/main.dart'), isTrue);
    });

    test('saves the open document and clears its dirty state', () async {
      final original = await session.openFile('lib/main.dart');

      session.updateDocument(
        'lib/main.dart',
        original.copyWith(
          text: 'void main() { print("saved"); }',
          revision: 1,
        ),
      );

      await session.saveFile('lib/main.dart');

      expect(
        await workspace.readFile('lib/main.dart'),
        'void main() { print("saved"); }',
      );
      expect(session.isDirty('lib/main.dart'), isFalse);
    });

    test(
      'serializes consecutive saves and persists the latest document',
      () async {
        final firstWriteStarted = Completer<void>();
        final allowFirstWriteToFinish = Completer<void>();
        final delayedFileSystem = _FirstWriteDelayedWorkspaceFileSystem(
          delegate: fileSystem,
          firstWriteStarted: firstWriteStarted,
          allowFirstWriteToFinish: allowFirstWriteToFinish,
        );
        final delayedWorkspace = EditorWorkspace(
          id: 'serialized-workspace',
          rootPath: '/workspaces/serialized',
          fileSystem: delayedFileSystem,
        );
        final delayedSession = WorkspaceDocumentSession(
          workspace: delayedWorkspace,
        );

        final original = await delayedSession.openFile('lib/main.dart');

        delayedSession.updateDocument(
          'lib/main.dart',
          original.copyWith(text: 'first version', revision: 1),
        );
        final firstSave = delayedSession.saveFile('lib/main.dart');

        await firstWriteStarted.future;

        delayedSession.updateDocument(
          'lib/main.dart',
          original.copyWith(text: 'latest version', revision: 2),
        );
        final secondSave = delayedSession.saveFile('lib/main.dart');

        allowFirstWriteToFinish.complete();
        await Future.wait([firstSave, secondSave]);

        expect(
          delayedFileSystem.writtenContents,
          ['first version', 'latest version'],
        );
        expect(
          await delayedWorkspace.readFile('lib/main.dart'),
          'latest version',
        );
        expect(delayedSession.isDirty('lib/main.dart'), isFalse);
      },
    );

    test('prevents closing while a save is in progress', () async {
      final writeStarted = Completer<void>();
      final allowWriteToFinish = Completer<void>();
      final delayedFileSystem = _FirstWriteDelayedWorkspaceFileSystem(
        delegate: fileSystem,
        firstWriteStarted: writeStarted,
        allowFirstWriteToFinish: allowWriteToFinish,
      );
      final delayedWorkspace = EditorWorkspace(
        id: 'closing-workspace',
        rootPath: '/workspaces/closing',
        fileSystem: delayedFileSystem,
      );
      final delayedSession = WorkspaceDocumentSession(
        workspace: delayedWorkspace,
      );

      final original = await delayedSession.openFile('lib/main.dart');
      delayedSession.updateDocument(
        'lib/main.dart',
        original.copyWith(text: 'pending save', revision: 1),
      );

      final save = delayedSession.saveFile('lib/main.dart');
      await writeStarted.future;

      expect(
        () => delayedSession.close(discardChanges: true),
        throwsStateError,
      );
      expect(delayedSession.isClosed, isFalse);
      expect(delayedSession.openDocuments.isOpen('lib/main.dart'), isTrue);
      expect(delayedSession.isDirty('lib/main.dart'), isTrue);

      allowWriteToFinish.complete();
      await save;

      expect(delayedSession.isDirty('lib/main.dart'), isFalse);
      delayedSession.close();
      expect(delayedSession.isClosed, isTrue);
    });

    test('does not mark edits made during a save as saved', () async {
      final writeStarted = Completer<void>();
      final allowWriteToFinish = Completer<void>();

      final delayedFileSystem = _FirstWriteDelayedWorkspaceFileSystem(
        delegate: fileSystem,
        firstWriteStarted: writeStarted,
        allowFirstWriteToFinish: allowWriteToFinish,
      );
      final delayedWorkspace = EditorWorkspace(
        id: 'delayed-workspace',
        rootPath: '/workspaces/delayed',
        fileSystem: delayedFileSystem,
      );
      final delayedSession = WorkspaceDocumentSession(
        workspace: delayedWorkspace,
      );

      final original = await delayedSession.openFile('lib/main.dart');
      delayedSession.updateDocument(
        'lib/main.dart',
        original.copyWith(text: 'saving version', revision: 1),
      );

      final save = delayedSession.saveFile('lib/main.dart');
      await writeStarted.future;

      delayedSession.updateDocument(
        'lib/main.dart',
        original.copyWith(text: 'newer edit', revision: 2),
      );

      allowWriteToFinish.complete();
      await save;

      expect(
        await delayedWorkspace.readFile('lib/main.dart'),
        'saving version',
      );
      expect(delayedSession.isDirty('lib/main.dart'), isTrue);
    });

    test('recovers after a failed save and releases pending counters',
        () async {
      final failingFileSystem = _FailFirstWriteWorkspaceFileSystem(
        delegate: fileSystem,
      );
      final failingWorkspace = EditorWorkspace(
        id: 'failing-workspace',
        rootPath: '/workspaces/failing',
        fileSystem: failingFileSystem,
      );
      final failingSession = WorkspaceDocumentSession(
        workspace: failingWorkspace,
      );

      final original = await failingSession.openFile('lib/main.dart');
      failingSession.updateDocument(
        'lib/main.dart',
        original.copyWith(text: 'recovered content', revision: 1),
      );

      await expectLater(
        failingSession.saveFile('lib/main.dart'),
        throwsStateError,
      );

      expect(failingSession.isDirty('lib/main.dart'), isTrue);
      expect(failingSession.isClosed, isFalse);

      await failingSession.saveFile('lib/main.dart');

      expect(
        await failingWorkspace.readFile('lib/main.dart'),
        'recovered content',
      );
      expect(failingSession.isDirty('lib/main.dart'), isFalse);

      failingSession.close();
      expect(failingSession.isClosed, isTrue);
    });

    test('rejects saving a document that is not open', () async {
      await expectLater(
        session.saveFile('lib/missing.dart'),
        throwsStateError,
      );
    });

    test('prevents closing a file while its save is in progress', () async {
      final writeStarted = Completer<void>();
      final allowWriteToFinish = Completer<void>();
      final delayedFileSystem = _FirstWriteDelayedWorkspaceFileSystem(
        delegate: fileSystem,
        firstWriteStarted: writeStarted,
        allowFirstWriteToFinish: allowWriteToFinish,
      );
      final delayedWorkspace = EditorWorkspace(
        id: 'closing-file-workspace',
        rootPath: '/workspaces/closing-file',
        fileSystem: delayedFileSystem,
      );
      final delayedSession = WorkspaceDocumentSession(
        workspace: delayedWorkspace,
      );

      final original = await delayedSession.openFile('lib/main.dart');
      delayedSession.updateDocument(
        'lib/main.dart',
        original.copyWith(text: 'pending save', revision: 1),
      );

      final save = delayedSession.saveFile('lib/main.dart');
      await writeStarted.future;

      expect(
        () => delayedSession.closeFile(
          'lib/main.dart',
          discardChanges: true,
        ),
        throwsStateError,
      );
      expect(delayedSession.openDocuments.isOpen('lib/main.dart'), isTrue);
      expect(delayedSession.isDirty('lib/main.dart'), isTrue);

      allowWriteToFinish.complete();
      await save;

      expect(delayedSession.isDirty('lib/main.dart'), isFalse);
      expect(delayedSession.closeFile('lib/main.dart'), isNotNull);
      expect(delayedSession.openDocuments.isOpen('lib/main.dart'), isFalse);
      delayedSession.close();
    });

    test('protects dirty documents when closing a file', () async {
      final original = await session.openFile('lib/main.dart');

      session.updateDocument(
        'lib/main.dart',
        original.copyWith(text: 'changed', revision: 1),
      );

      expect(
        () => session.closeFile('lib/main.dart'),
        throwsStateError,
      );
      expect(session.openDocuments.isOpen('lib/main.dart'), isTrue);
      expect(session.isDirty('lib/main.dart'), isTrue);
    });

    test('closes a dirty file when discard is explicit', () async {
      final original = await session.openFile('lib/main.dart');

      session.updateDocument(
        'lib/main.dart',
        original.copyWith(text: 'changed', revision: 1),
      );

      final closed = session.closeFile(
        'lib/main.dart',
        discardChanges: true,
      );

      expect(closed?.text, 'changed');
      expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
    });

    test(
      'does not close the session when dirty documents are protected',
      () async {
        final original = await session.openFile('lib/main.dart');

        session.updateDocument(
          'lib/main.dart',
          original.copyWith(text: 'changed', revision: 1),
        );

        expect(session.close, throwsStateError);
        expect(session.isClosed, isFalse);
        expect(session.openDocuments.isOpen('lib/main.dart'), isTrue);
      },
    );

    test('closes all documents when discard is explicit', () async {
      await session.openFile('lib/main.dart');
      await session.openFile('README.md');

      session.close(discardChanges: true);

      expect(session.isClosed, isTrue);
      expect(session.openDocuments.isEmpty, isTrue);
    });

    test('can reuse an injected document store', () {
      final sharedStore = OpenDocumentStore();
      final sharedSession = WorkspaceDocumentSession(
        workspace: workspace,
        openDocuments: sharedStore,
      );

      expect(sharedSession.openDocuments, same(sharedStore));
    });

    test('rejects operations after the session is closed', () async {
      session.close();

      expect(() => session.listFiles(), throwsStateError);
      await expectLater(
        session.openFile('lib/main.dart'),
        throwsStateError,
      );
      expect(
        () => session.updateDocument(
          'lib/main.dart',
          const EditorDocument(id: 'document', text: ''),
        ),
        throwsStateError,
      );
      expect(
        () => session.isDirty('lib/main.dart'),
        throwsStateError,
      );
    });
  });
}

class _FirstWriteDelayedWorkspaceFileSystem implements WorkspaceFileSystem {
  _FirstWriteDelayedWorkspaceFileSystem({
    required this.delegate,
    required this.firstWriteStarted,
    required this.allowFirstWriteToFinish,
  });

  final WorkspaceFileSystem delegate;
  final Completer<void> firstWriteStarted;
  final Completer<void> allowFirstWriteToFinish;
  final List<String> writtenContents = [];

  @override
  Future<List<WorkspaceFile>> listFiles() => delegate.listFiles();

  @override
  Future<bool> exists(String relativePath) => delegate.exists(relativePath);

  @override
  Future<String> readFile(String relativePath) =>
      delegate.readFile(relativePath);

  @override
  Future<void> writeFile(String relativePath, String content) async {
    writtenContents.add(content);

    if (writtenContents.length == 1) {
      firstWriteStarted.complete();
      await allowFirstWriteToFinish.future;
    }

    await delegate.writeFile(relativePath, content);
  }

  @override
  Future<bool> deleteFile(String relativePath) =>
      delegate.deleteFile(relativePath);
}

class _FailFirstWriteWorkspaceFileSystem implements WorkspaceFileSystem {
  _FailFirstWriteWorkspaceFileSystem({required this.delegate});

  final WorkspaceFileSystem delegate;
  bool _shouldFail = true;

  @override
  Future<List<WorkspaceFile>> listFiles() => delegate.listFiles();

  @override
  Future<bool> exists(String relativePath) => delegate.exists(relativePath);

  @override
  Future<String> readFile(String relativePath) =>
      delegate.readFile(relativePath);

  @override
  Future<void> writeFile(String relativePath, String content) async {
    if (_shouldFail) {
      _shouldFail = false;
      throw StateError('Simulated first write failure');
    }
    await delegate.writeFile(relativePath, content);
  }

  @override
  Future<bool> deleteFile(String relativePath) =>
      delegate.deleteFile(relativePath);
}
