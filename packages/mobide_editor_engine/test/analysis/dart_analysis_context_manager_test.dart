import 'dart:io';

import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

String get testSdkPath {
  return p.dirname(p.dirname(Platform.resolvedExecutable));
}

Future<WorkspaceSnapshot> createTestSnapshot({
  String rootPath = '/mobide/analysis_test',
  Map<String, String> files = const {
    'lib/main.dart': 'void main() {}',
    'lib/helper.dart': 'class Helper {}',
  },
}) async {
  final workspace = EditorWorkspace(
    id: 'analysis-test',
    rootPath: rootPath,
    fileSystem: MemoryWorkspaceFileSystem(
      initialFiles: files,
    ),
  );

  return WorkspaceSnapshot.capture(
    workspace: workspace,
    openDocuments: OpenDocumentStore(),
  );
}

void main() {
  group('DartAnalysisContextManager', () {
    test('creates a context for workspace Dart files without package config',
        () async {
      final snapshot = await createTestSnapshot();

      final configuration = AnalysisConfiguration(
        workspaceRoot: snapshot.rootPath,
        sdkPath: testSdkPath,
      );

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: configuration,
      );

      try {
        final mainContext = manager.contextFor(
          '/mobide/analysis_test/lib/main.dart',
        );
        final helperContext = manager.contextFor(
          '/mobide/analysis_test/lib/helper.dart',
        );

        expect(mainContext, same(helperContext));
      } finally {
        await manager.dispose();
      }
    });

    test('rejects a snapshot with a different workspace root', () async {
      final snapshot = await createTestSnapshot();

      final configuration = AnalysisConfiguration(
        workspaceRoot: '/mobide/another_project',
        sdkPath: testSdkPath,
      );

      expect(
        () => DartAnalysisContextManager(
          snapshot: snapshot,
          configuration: configuration,
        ),
        throwsArgumentError,
      );
    });

    test('rejects paths outside the workspace', () async {
      final snapshot = await createTestSnapshot();

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        expect(
          () => manager.contextFor('/mobide/other/main.dart'),
          throwsArgumentError,
        );
      } finally {
        await manager.dispose();
      }
    });

    test('rejects files that are not in the snapshot', () async {
      final snapshot = await createTestSnapshot();

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        expect(
          () => manager.contextFor(
            '/mobide/analysis_test/lib/missing.dart',
          ),
          throwsArgumentError,
        );
      } finally {
        await manager.dispose();
      }
    });

    test('rejects context access after disposal', () async {
      final snapshot = await createTestSnapshot();

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      await manager.dispose();

      expect(
        () => manager.contextFor(
          '/mobide/analysis_test/lib/main.dart',
        ),
        throwsStateError,
      );
    });
  });
}
