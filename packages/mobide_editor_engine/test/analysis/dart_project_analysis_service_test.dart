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
