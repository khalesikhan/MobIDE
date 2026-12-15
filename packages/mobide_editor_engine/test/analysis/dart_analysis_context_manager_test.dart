import 'dart:io';

import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:mobide_editor_engine/src/analysis/dart_analysis_context_manager.dart';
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

    test('notifies Analyzer when a Dart file changes', () async {
      final snapshot = await createTestSnapshot();

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        final updatedSnapshot = await createTestSnapshot(
          files: {
            'lib/main.dart': 'void main() { print(1); }',
            'lib/helper.dart': 'class Helper {}',
          },
        );

        final affected = await manager.updateSnapshot(updatedSnapshot);

        expect(affected, contains('lib/main.dart'));
        expect(manager.snapshot, same(updatedSnapshot));
      } finally {
        await manager.dispose();
      }
    });

    test('notifies Analyzer when a Dart file is added', () async {
      final snapshot = await createTestSnapshot();

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        final updatedSnapshot = await createTestSnapshot(
          files: {
            'lib/main.dart': 'void main() {}',
            'lib/helper.dart': 'class Helper {}',
            'lib/new_file.dart': 'class NewFile {}',
          },
        );

        final affected = await manager.updateSnapshot(updatedSnapshot);

        expect(affected, contains('lib/new_file.dart'));
        expect(manager.snapshot, same(updatedSnapshot));
        expect(
          manager.contextFor('/mobide/analysis_test/lib/new_file.dart'),
          same(manager.contextFor('/mobide/analysis_test/lib/main.dart')),
        );
      } finally {
        await manager.dispose();
      }
    });

    test('notifies Analyzer when a Dart file is removed', () async {
      final snapshot = await createTestSnapshot();

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        final updatedSnapshot = await createTestSnapshot(
          files: {
            'lib/main.dart': 'void main() {}',
          },
        );

        final affected = await manager.updateSnapshot(updatedSnapshot);

        expect(affected, contains('lib/helper.dart'));
        expect(manager.snapshot, same(updatedSnapshot));
        expect(
          () => manager.contextFor(
            '/mobide/analysis_test/lib/helper.dart',
          ),
          throwsArgumentError,
        );
      } finally {
        await manager.dispose();
      }
    });

    test('does not send non-Dart changes to Analyzer', () async {
      final snapshot = await createTestSnapshot(
        files: {
          'lib/main.dart': 'void main() {}',
          'assets/data.json': '{"value": 1}',
        },
      );

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        final updatedSnapshot = await createTestSnapshot(
          files: {
            'lib/main.dart': 'void main() {}',
            'assets/data.json': '{"value": 2}',
          },
        );

        final affected = await manager.updateSnapshot(updatedSnapshot);

        expect(affected, isEmpty);
        expect(manager.snapshot, same(updatedSnapshot));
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
