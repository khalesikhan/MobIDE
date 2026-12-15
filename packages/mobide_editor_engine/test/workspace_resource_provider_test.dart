import 'dart:io' as io;

import 'package:analyzer/file_system/file_system.dart' as fs;

import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:test/test.dart';

Future<WorkspaceSnapshot> createSnapshot(
  String rootPath, {
  String workspaceId = 'provider-test',
  Map<String, String> files = const {},
}) async {
  final workspace = EditorWorkspace(
    id: workspaceId,
    rootPath: rootPath,
    fileSystem: MemoryWorkspaceFileSystem(initialFiles: files),
  );

  return WorkspaceSnapshot.capture(
    workspace: workspace,
    openDocuments: OpenDocumentStore(),
  );
}

void main() {
  group('WorkspaceResourceProvider', () {
    test('reads snapshot files through the virtual provider', () async {
      final snapshot = await createSnapshot(
        '/mobide/provider',
        files: {
          'lib/main.dart': 'void main() {}',
          'README.md': 'MobIDE',
        },
      );
      final provider = WorkspaceResourceProvider(snapshot: snapshot);

      final file = provider.getFile('/mobide/provider/lib/main.dart');

      expect(file.exists, isTrue);
      expect(file.readAsStringSync(), 'void main() {}');
      expect(file.provider, same(provider));

      provider.dispose();
    });

    test('exposes virtual folders and their direct children', () async {
      final snapshot = await createSnapshot(
        '/mobide/provider',
        files: {'lib/src/main.dart': 'void main() {}'},
      );
      final provider = WorkspaceResourceProvider(snapshot: snapshot);

      final folder = provider.getFolder('/mobide/provider/lib');

      expect(folder.exists, isTrue);
      expect(folder.contains('/mobide/provider/lib/src'), isTrue);
      expect(folder.getChildren().map((item) => item.shortName), ['src']);

      provider.dispose();
    });

    test('does not expose physical files inside the workspace', () async {
      final directory = await io.Directory.systemTemp.createTemp(
        'mobide-provider-',
      );
      try {
        final oldFile = io.File('${directory.path}/old.dart');
        await oldFile.writeAsString('old physical content');

        final snapshot = await createSnapshot(directory.path);
        final provider = WorkspaceResourceProvider(snapshot: snapshot);

        expect(provider.getFile(oldFile.path).exists, isFalse);

        provider.dispose();
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('delegates paths outside the workspace to physical storage', () async {
      final directory = await io.Directory.systemTemp.createTemp(
        'mobide-provider-',
      );
      try {
        final externalFile = io.File('${directory.path}/external.dart');
        await externalFile.writeAsString('external content');

        final snapshot = await createSnapshot(
          '${directory.path}/workspace',
        );
        final provider = WorkspaceResourceProvider(snapshot: snapshot);

        expect(
          provider.getFile(externalFile.path).readAsStringSync(),
          'external content',
        );

        provider.dispose();
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('exposes a virtual parent without physical siblings', () async {
      final directory = await io.Directory.systemTemp.createTemp(
        'mobide-provider-',
      );
      try {
        final workspaceRoot = '${directory.path}/workspace';
        final outsideFile = io.File('${directory.path}/outside.txt');
        await outsideFile.writeAsString('outside');

        final snapshot = await createSnapshot(workspaceRoot);
        final provider = WorkspaceResourceProvider(snapshot: snapshot);

        final parent = provider.getFolder(workspaceRoot).parent;

        expect(parent.path, directory.path);
        expect(parent.provider, same(provider));
        expect(
          parent.getChildren().map((item) => item.shortName),
          ['workspace'],
        );
        expect(
          provider.getFile(outsideFile.path).readAsStringSync(),
          'outside',
        );
        expect(
          () => parent.getChild('outside.txt'),
          throwsArgumentError,
        );
        final virtualOutsideFile = parent.getChildAssumingFile('outside.txt');

        expect(virtualOutsideFile.path, outsideFile.path);
        expect(virtualOutsideFile.exists, isFalse);

        provider.dispose();
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('prevents child paths from escaping the workspace', () async {
      final snapshot = await createSnapshot(
        '/mobide/provider',
        files: {'lib/src/main.dart': 'void main() {}'},
      );
      final provider = WorkspaceResourceProvider(snapshot: snapshot);
      final folder = provider.getFolder('/mobide/provider/lib');

      expect(
        () => folder.canonicalizePath('../../outside.dart'),
        throwsArgumentError,
      );
      expect(
        () => folder.getChild('../../outside.dart'),
        throwsArgumentError,
      );
      expect(
        () => folder.getChildAssumingFile('../../outside.dart'),
        throwsArgumentError,
      );
      expect(
        () => folder.getChildAssumingFolder('../../outside'),
        throwsArgumentError,
      );

      provider.dispose();
    });

    test('updates changed, added, and removed snapshot files', () async {
      final original = await createSnapshot(
        '/mobide/provider',
        files: {
          'lib/main.dart': 'void main() {}',
          'lib/keep.dart': 'class Keep {}',
          'lib/old/removed.dart': 'class Removed {}',
        },
      );
      final provider = WorkspaceResourceProvider(snapshot: original);

      final updated = await createSnapshot(
        '/mobide/provider',
        files: {
          'lib/main.dart': 'void main() { print(1); }',
          'lib/keep.dart': 'class Keep {}',
          'lib/new/deep/added.dart': 'class Added {}',
        },
      );

      final changedPaths = provider.updateSnapshot(updated);

      expect(
        changedPaths,
        equals({
          'lib/main.dart',
          'lib/new/deep/added.dart',
          'lib/old/removed.dart',
        }),
      );

      expect(
        provider.getFile('/mobide/provider/lib/main.dart').readAsStringSync(),
        'void main() { print(1); }',
      );
      expect(
        provider.getFile('/mobide/provider/lib/keep.dart').readAsStringSync(),
        'class Keep {}',
      );
      expect(
        provider
            .getFile('/mobide/provider/lib/new/deep/added.dart')
            .readAsStringSync(),
        'class Added {}',
      );
      expect(
        provider.getFile('/mobide/provider/lib/old/removed.dart').exists,
        isFalse,
      );
      expect(
        provider.getFolder('/mobide/provider/lib/old').exists,
        isFalse,
      );
      expect(
        provider.getFolder('/mobide/provider/lib/new/deep').exists,
        isTrue,
      );

      provider.dispose();
    });

    test('preserves non-empty folders when removing a file', () async {
      final original = await createSnapshot(
        '/mobide/provider',
        files: {
          'lib/remove.dart': 'class Remove {}',
          'lib/keep.dart': 'class Keep {}',
        },
      );
      final provider = WorkspaceResourceProvider(snapshot: original);

      final updated = await createSnapshot(
        '/mobide/provider',
        files: {'lib/keep.dart': 'class Keep {}'},
      );

      provider.updateSnapshot(updated);

      expect(provider.getFolder('/mobide/provider/lib').exists, isTrue);
      expect(
        provider.getFile('/mobide/provider/lib/keep.dart').exists,
        isTrue,
      );

      provider.dispose();
    });

    test('rejects snapshots from a different workspace identity', () async {
      final original = await createSnapshot('/mobide/provider');
      final provider = WorkspaceResourceProvider(snapshot: original);
      final other = await createSnapshot(
        '/mobide/provider',
        workspaceId: 'another-workspace',
      );

      expect(() => provider.updateSnapshot(other), throwsArgumentError);
      expect(provider.snapshot, same(original));

      provider.dispose();
    });

    test('rejects snapshots with a different workspace root', () async {
      final original = await createSnapshot('/mobide/provider');
      final provider = WorkspaceResourceProvider(snapshot: original);
      final other = await createSnapshot('/mobide/other');

      expect(() => provider.updateSnapshot(other), throwsArgumentError);
      expect(provider.snapshot, same(original));

      provider.dispose();
    });

    test('updated snapshot resources remain read-only', () async {
      final original = await createSnapshot('/mobide/provider');
      final provider = WorkspaceResourceProvider(snapshot: original);
      final updated = await createSnapshot(
        '/mobide/provider',
        files: {'lib/main.dart': 'void main() {}'},
      );

      provider.updateSnapshot(updated);

      final file = provider.getFile('/mobide/provider/lib/main.dart');

      expect(file.readAsStringSync(), 'void main() {}');
      expect(
        () => file.writeAsStringSync('changed'),
        throwsUnsupportedError,
      );
      expect(() => file.delete(), throwsUnsupportedError);

      provider.dispose();
    });

    test('keeps snapshot files and folders read-only', () async {
      final snapshot = await createSnapshot(
        '/mobide/provider',
        files: {'lib/main.dart': 'void main() {}'},
      );
      final provider = WorkspaceResourceProvider(snapshot: snapshot);
      final file = provider.getFile('/mobide/provider/lib/main.dart');
      final folder = provider.getFolder('/mobide/provider/lib');

      expect(
        () => file.writeAsStringSync('changed'),
        throwsUnsupportedError,
      );
      expect(() => file.delete(), throwsUnsupportedError);
      expect(() => folder.create(), throwsUnsupportedError);
      expect(file.readAsStringSync(), 'void main() {}');

      provider.dispose();
    });

    test('keeps external physical files writable', () async {
      final directory = await io.Directory.systemTemp.createTemp(
        'mobide-provider-',
      );
      try {
        final workspaceRoot = '${directory.path}/workspace';
        final externalFile = io.File('${directory.path}/external.txt');
        await externalFile.writeAsString('before');

        final snapshot = await createSnapshot(workspaceRoot);
        final provider = WorkspaceResourceProvider(snapshot: snapshot);

        provider.getFile(externalFile.path).writeAsStringSync('after');

        expect(await externalFile.readAsString(), 'after');
        provider.dispose();
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('prevents copying external files into the workspace', () async {
      final directory = await io.Directory.systemTemp.createTemp(
        'mobide-provider-',
      );
      try {
        final workspaceRoot = '${directory.path}/workspace';
        final externalFile = io.File('${directory.path}/external.txt');
        await externalFile.writeAsString('external');

        final snapshot = await createSnapshot(workspaceRoot);
        final provider = WorkspaceResourceProvider(snapshot: snapshot);

        expect(
          () => provider
              .getFile(externalFile.path)
              .copyTo(provider.getFolder(workspaceRoot)),
          throwsUnsupportedError,
        );

        provider.dispose();
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('prevents copying external folders into the workspace', () async {
      final directory = await io.Directory.systemTemp.createTemp(
        'mobide-provider-',
      );
      try {
        final workspaceRoot = '${directory.path}/workspace';
        final externalFolder = io.Directory('${directory.path}/external');
        await externalFolder.create();
        await io.File('${externalFolder.path}/source.txt')
            .writeAsString('external');

        final snapshot = await createSnapshot(workspaceRoot);
        final provider = WorkspaceResourceProvider(snapshot: snapshot);

        expect(
          () => provider
              .getFolder(externalFolder.path)
              .copyTo(provider.getFolder(workspaceRoot)),
          throwsUnsupportedError,
        );

        provider.dispose();
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('prevents creating links inside the workspace', () async {
      final snapshot = await createSnapshot('/mobide/provider');
      final provider = WorkspaceResourceProvider(snapshot: snapshot);

      expect(
        () => provider.getLink('/mobide/provider/new.link').create('target'),
        throwsUnsupportedError,
      );

      provider.dispose();
    });

    test('rejects non-absolute and non-normalized roots', () async {
      final relativeSnapshot = await createSnapshot('relative/project');

      expect(
        () => WorkspaceResourceProvider(snapshot: relativeSnapshot),
        throwsArgumentError,
      );

      final unnormalizedSnapshot = await createSnapshot('/mobide/../project');

      expect(
        () => WorkspaceResourceProvider(snapshot: unnormalizedSnapshot),
        throwsArgumentError,
      );
    });

    test('routes external file symlinks into the workspace snapshot', () async {
      final directory = await io.Directory.systemTemp.createTemp(
        'mobide-provider-',
      );
      try {
        final workspaceRoot = '${directory.path}/workspace';
        await io.Directory(workspaceRoot).create();

        final physicalFile = io.File('$workspaceRoot/secret.txt');
        await physicalFile.writeAsString('physical secret');

        final link = io.Link('${directory.path}/external-link.txt');
        await link.create(physicalFile.path);

        final snapshot = await createSnapshot(
          workspaceRoot,
          files: {'secret.txt': 'snapshot content'},
        );
        final provider = WorkspaceResourceProvider(snapshot: snapshot);

        final linkedFile = provider.getFile(link.path);
        expect(linkedFile.readAsStringSync(), 'snapshot content');

        final resolved = linkedFile.resolveSymbolicLinksSync();
        expect(resolved.path, '$workspaceRoot/secret.txt');
        expect((resolved as fs.File).readAsStringSync(), 'snapshot content');

        provider.dispose();
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('does not expose hidden physical files through external symlinks',
        () async {
      final directory = await io.Directory.systemTemp.createTemp(
        'mobide-provider-',
      );
      try {
        final workspaceRoot = '${directory.path}/workspace';
        await io.Directory(workspaceRoot).create();

        final hiddenFile = io.File('$workspaceRoot/hidden.txt');
        await hiddenFile.writeAsString('must remain hidden');

        final link = io.Link('${directory.path}/hidden-link.txt');
        await link.create(hiddenFile.path);

        final snapshot = await createSnapshot(workspaceRoot);
        final provider = WorkspaceResourceProvider(snapshot: snapshot);

        expect(provider.getFile(link.path).exists, isFalse);

        provider.dispose();
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('routes external folder symlinks into the workspace snapshot',
        () async {
      final directory = await io.Directory.systemTemp.createTemp(
        'mobide-provider-',
      );
      try {
        final workspaceRoot = '${directory.path}/workspace';
        final physicalFolder = io.Directory('$workspaceRoot/lib');
        await physicalFolder.create(recursive: true);
        await io.File('${physicalFolder.path}/hidden.dart')
            .writeAsString('physical content');

        final link = io.Link('${directory.path}/external-lib');
        await link.create(physicalFolder.path);

        final snapshot = await createSnapshot(
          workspaceRoot,
          files: {'lib/main.dart': 'void main() {}'},
        );
        final provider = WorkspaceResourceProvider(snapshot: snapshot);

        final linkedFolder = provider.getFolder(link.path);
        expect(
          linkedFolder.getChildren().map((item) => item.shortName),
          ['main.dart'],
        );

        provider.dispose();
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('copies external files between folders of the same provider',
        () async {
      final directory = await io.Directory.systemTemp.createTemp(
        'mobide-provider-',
      );
      try {
        final workspaceRoot = '${directory.path}/workspace';
        final source = io.File('${directory.path}/source.txt');
        final destination = io.Directory('${directory.path}/destination');
        await source.writeAsString('copy content');
        await destination.create();

        final snapshot = await createSnapshot(workspaceRoot);
        final provider = WorkspaceResourceProvider(snapshot: snapshot);

        final copied = provider
            .getFile(source.path)
            .copyTo(provider.getFolder(destination.path));

        expect(copied.readAsStringSync(), 'copy content');

        provider.dispose();
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('rejects lookups after disposal', () async {
      final snapshot = await createSnapshot('/mobide/provider');
      final provider = WorkspaceResourceProvider(snapshot: snapshot);

      provider.dispose();

      expect(
        () => provider.getFile('/mobide/provider/main.dart'),
        throwsStateError,
      );
    });
  });
}
