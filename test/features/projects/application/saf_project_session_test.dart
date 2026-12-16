import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/application/saf_project_session.dart';
import 'package:mobide/features/projects/data/saf_project_repository.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

void main() {
  late _MemoryWorkspaceFileSystem fileSystem;
  late SafProjectSession session;

  setUp(() {
    fileSystem = _MemoryWorkspaceFileSystem({
      'lib/main.dart': 'void main() {}',
      'README.md': '# MobIDE',
    });

    session = SafProjectSession(
      project: SafProjectRecord(
        name: 'MobIDE',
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
    files[relativePath] = content;
  }

  @override
  Future<bool> deleteFile(String relativePath) async {
    return files.remove(relativePath) != null;
  }
}
