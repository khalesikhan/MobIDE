import 'dart:io';

import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

String get testSdkPath =>
    p.dirname(p.dirname(Platform.resolvedExecutable));

Future<WorkspaceSnapshot> createAnalysisSnapshot(
  Map<String, String> files,
) async {
  final workspace = EditorWorkspace(
    id: 'project-analysis-test',
    rootPath: '/mobide/project_analysis_test',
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
  group('DartProjectAnalysisService', () {
    test('resolves symbols imported from another workspace file', () async {
      final snapshot = await createAnalysisSnapshot({
        'lib/main.dart': '''
import 'helper.dart';

void main() {
  final helper = Helper();
  helper.value();
}
''',
        'lib/helper.dart': '''
class Helper {
  String value() => 'ok';
}
''',
      });

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        final service = DartProjectAnalysisService(
          contextManager: manager,
        );

        final diagnostics = await service.analyzeFile(
          '/mobide/project_analysis_test/lib/main.dart',
        );

        expect(
          diagnostics.where(
            (diagnostic) =>
                diagnostic.severity == DiagnosticSeverity.error,
          ),
          isEmpty,
          reason: 'Imported workspace symbols should resolve correctly.',
        );
      } finally {
        await manager.dispose();
      }
    });

    test('reports undefined functions with workspace-relative file paths',
        () async {
      final snapshot = await createAnalysisSnapshot({
        'lib/main.dart': '''
void main() {
  missingFunction();
}
''',
      });

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        final service = DartProjectAnalysisService(
          contextManager: manager,
        );

        final diagnostics = await service.analyzeFile(
          '/mobide/project_analysis_test/lib/main.dart',
        );

        final diagnostic = diagnostics.firstWhere(
          (item) =>
              item.message.contains('missingFunction') &&
              item.severity == DiagnosticSeverity.error,
        );

        expect(diagnostic.filePath, 'lib/main.dart');
        expect(diagnostic.startOffset, greaterThanOrEqualTo(0));
        expect(diagnostic.length, greaterThan(0));
      } finally {
        await manager.dispose();
      }
    });

    test('analyzes all Dart workspace files and aggregates diagnostics',
        () async {
      final snapshot = await createAnalysisSnapshot({
        'README.md': '# Sample project',
        'assets/data.json': '{"enabled": true}',
        'lib/main.dart': '''
import 'helper.dart';

void main() {
  final helper = Helper();
  helper.value();
}
''',
        'lib/helper.dart': '''
class Helper {
  String value() => 'ok';
}
''',
        'lib/broken.dart': '''
void broken() {
  missingFunction();
}
''',
      });

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        final service = DartProjectAnalysisService(
          contextManager: manager,
        );

        final diagnostics = await service.analyzeWorkspace();

        expect(
          diagnostics,
          isNotEmpty,
          reason: 'The undefined function should produce a diagnostic.',
        );

        expect(
          diagnostics.where(
            (item) => item.filePath == 'lib/main.dart',
          ),
          isEmpty,
          reason: 'The main file should resolve its imported symbols.',
        );

        expect(
          diagnostics.where(
            (item) => item.filePath == 'lib/helper.dart',
          ),
          isEmpty,
          reason: 'The helper file should not contain diagnostics.',
        );

        final brokenDiagnostics = diagnostics.where(
          (item) =>
              item.filePath == 'lib/broken.dart' &&
              item.message.contains('missingFunction') &&
              item.severity == DiagnosticSeverity.error,
        );

        expect(
          brokenDiagnostics,
          isNotEmpty,
          reason: 'The semantic error should be associated with broken.dart.',
        );

        expect(
          diagnostics.every(
            (item) => item.filePath != null &&
                item.filePath!.endsWith('.dart'),
          ),
          isTrue,
          reason: 'Non-Dart workspace files must not be analyzed.',
        );
      } finally {
        await manager.dispose();
      }
    });

    test('reanalyzes importing files when an imported file changes', () async {
      final snapshot = await createAnalysisSnapshot({
        'lib/main.dart': '''
import 'helper.dart';

void main() {
  Helper().value();
}
''',
        'lib/helper.dart': '''
class Helper {
  String value() => 'ok';
}
''',
      });

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        final service = DartProjectAnalysisService(
          contextManager: manager,
        );

        final initialDiagnostics = await service.analyzeFile(
          '/mobide/project_analysis_test/lib/main.dart',
        );

        expect(
          initialDiagnostics.where(
            (item) => item.severity == DiagnosticSeverity.error,
          ),
          isEmpty,
        );

        final updatedSnapshot = await createAnalysisSnapshot({
          'lib/main.dart': '''
import 'helper.dart';

void main() {
  Helper().value();
}
''',
          'lib/helper.dart': '''
class Helper {}
''',
        });

        final affectedPaths = await service.updateWorkspace(updatedSnapshot);

        expect(affectedPaths, contains('lib/helper.dart'));
        expect(affectedPaths, contains('lib/main.dart'));

        final updatedDiagnostics = await service.analyzeFile(
          '/mobide/project_analysis_test/lib/main.dart',
        );

        expect(
          updatedDiagnostics.any(
            (item) =>
                item.severity == DiagnosticSeverity.error &&
                item.message.contains('value'),
          ),
          isTrue,
          reason: 'The importing file must be reanalyzed after its dependency changes.',
        );
      } finally {
        await manager.dispose();
      }
    });

    test('reuses cached diagnostics when file content is unchanged', () async {
      final snapshot = await createAnalysisSnapshot({
        'lib/main.dart': '''
void main() {
  missingFunction();
}
''',
      });

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        final service = DartProjectAnalysisService(
          contextManager: manager,
        );

        final firstResult = await service.analyzeFile(
          '/mobide/project_analysis_test/lib/main.dart',
        );

        expect(firstResult, isNotEmpty);
        final secondResult = await service.analyzeFile(
          '/mobide/project_analysis_test/lib/main.dart',
        );

        expect(secondResult, same(firstResult));
      } finally {
        await manager.dispose();
      }
    });

    test('serializes analysis and workspace updates', () async {
      final snapshot = await createAnalysisSnapshot({
        'lib/main.dart': '''
void main() {
  missingFunction();
}
''',
      });

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        final service = DartProjectAnalysisService(
          contextManager: manager,
        );

        final updatedSnapshot = await createAnalysisSnapshot({
          'lib/main.dart': '''
void main() {}
''',
        });

        final initialAnalysis = service.analyzeFile(
          '/mobide/project_analysis_test/lib/main.dart',
        );

        final workspaceUpdate = service.updateWorkspace(
          updatedSnapshot,
        );

        final updatedAnalysis = service.analyzeFile(
          '/mobide/project_analysis_test/lib/main.dart',
        );

        final initialDiagnostics = await initialAnalysis;
        final affectedPaths = await workspaceUpdate;
        final updatedDiagnostics = await updatedAnalysis;

        expect(
          initialDiagnostics.any(
            (item) =>
                item.severity == DiagnosticSeverity.error &&
                item.message.contains('missingFunction'),
          ),
          isTrue,
          reason: 'The first analysis must use the initial workspace.',
        );

        expect(
          affectedPaths,
          contains('lib/main.dart'),
        );

        expect(
          updatedDiagnostics.where(
            (item) => item.severity == DiagnosticSeverity.error,
          ),
          isEmpty,
          reason: 'The final analysis must use the updated workspace.',
        );
      } finally {
        await manager.dispose();
      }
    });

    test('rejects files that are not Dart files', () async {
      final snapshot = await createAnalysisSnapshot({
        'lib/main.dart': 'void main() {}',
      });

      final manager = DartAnalysisContextManager(
        snapshot: snapshot,
        configuration: AnalysisConfiguration(
          workspaceRoot: snapshot.rootPath,
          sdkPath: testSdkPath,
        ),
      );

      try {
        final service = DartProjectAnalysisService(
          contextManager: manager,
        );

        expect(
          () => service.analyzeFile(
            '/mobide/project_analysis_test/lib/readme.txt',
          ),
          throwsArgumentError,
        );
      } finally {
        await manager.dispose();
      }
    });
  });
}
