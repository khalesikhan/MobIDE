import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:test/test.dart';

void main() {
  group('MemoryWorkspaceFileSystem', () {
    test('loads initial files', () async {
      final fileSystem = MemoryWorkspaceFileSystem(
        initialFiles: {
          'lib/main.dart': 'void main() {}',
        },
      );

      expect(await fileSystem.readFile('lib/main.dart'), 'void main() {}');
      expect(await fileSystem.exists('lib/main.dart'), isTrue);
    });

    test('normalizes Windows paths', () async {
      final fileSystem = MemoryWorkspaceFileSystem(
        initialFiles: {
          r'lib\main.dart': 'main',
        },
      );

      expect(await fileSystem.exists('lib/main.dart'), isTrue);
      expect(await fileSystem.readFile(r'lib\main.dart'), 'main');
    });

    test('lists files in sorted immutable order', () async {
      final fileSystem = MemoryWorkspaceFileSystem(
        initialFiles: {
          'lib/z.dart': 'z',
          'test/a_test.dart': 'test',
          'lib/a.dart': 'a',
        },
      );

      final files = await fileSystem.listFiles();

      expect(
        files.map((file) => file.path).toList(),
        ['lib/a.dart', 'lib/z.dart', 'test/a_test.dart'],
      );

      expect(
        () => files.add(WorkspaceFile(path: 'new.dart')),
        throwsUnsupportedError,
      );
    });

    test('writes new files and updates existing files', () async {
      final fileSystem = MemoryWorkspaceFileSystem();

      await fileSystem.writeFile('lib/main.dart', 'first');
      expect(await fileSystem.readFile('lib/main.dart'), 'first');

      await fileSystem.writeFile('lib/main.dart', 'updated');
      expect(await fileSystem.readFile('lib/main.dart'), 'updated');
    });

    test('deletes existing files', () async {
      final fileSystem = MemoryWorkspaceFileSystem(
        initialFiles: {
          'lib/main.dart': 'main',
        },
      );

      expect(await fileSystem.deleteFile('lib/main.dart'), isTrue);
      expect(await fileSystem.exists('lib/main.dart'), isFalse);
      expect(await fileSystem.deleteFile('lib/main.dart'), isFalse);
    });

    test('throws when reading a missing file', () async {
      final fileSystem = MemoryWorkspaceFileSystem();

      await expectLater(
        fileSystem.readFile('missing.dart'),
        throwsStateError,
      );
    });

    test('rejects invalid paths', () async {
      final fileSystem = MemoryWorkspaceFileSystem();

      await expectLater(
        fileSystem.readFile('../outside.dart'),
        throwsArgumentError,
      );

      await expectLater(
        fileSystem.writeFile('/outside.dart', 'content'),
        throwsArgumentError,
      );

      await expectLater(
        fileSystem.deleteFile('./main.dart'),
        throwsArgumentError,
      );
    });

    test('rejects duplicate normalized initial paths', () {
      expect(
        () => MemoryWorkspaceFileSystem(
          initialFiles: {
            r'lib\main.dart': 'first',
            'lib/main.dart': 'second',
          },
        ),
        throwsStateError,
      );
    });
  });
}
