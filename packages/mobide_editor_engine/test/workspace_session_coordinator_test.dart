import 'dart:io';

import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

String get testSdkPath =>
    p.dirname(p.dirname(Platform.resolvedExecutable));

late EditorWorkspace workspace;

Future<WorkspaceSessionCoordinator> createSession() async {
  workspace = EditorWorkspace(
    id: 'coordinator-test',
    rootPath: '/mobide/coordinator_test',
    fileSystem: MemoryWorkspaceFileSystem(
      initialFiles: {
        'lib/main.dart': 'void main() {}',
      },
    ),
  );

  return WorkspaceSessionCoordinator.create(
    workspace: workspace,
    configuration: AnalysisConfiguration(
      workspaceRoot: workspace.rootPath,
      sdkPath: testSdkPath,
    ),
  );
}

void main() {
  group('WorkspaceSessionCoordinator', () {
    late WorkspaceSessionCoordinator session;
    late EditorController controller;
    late bool controllerDisposed;

    setUp(() async {
      session = await createSession();
        controllerDisposed = false;

      controller = EditorController(
        document: const EditorDocument(
          id: 'main-document',
          text: 'void main() {}',
        ),
      );
    });

    tearDown(() async {
      await session.dispose();
        if (!controllerDisposed) {
          await controller.dispose();
        }
    });

    test('attaches controller and synchronizes document changes',
        () async {
      await session.attachDocument('lib/main.dart', controller);

      expect(session.openDocuments.isOpen('lib/main.dart'), isTrue);
      expect(
        session.openDocuments.get('lib/main.dart')?.text,
        'void main() {}',
      );

      controller.replaceText('void main() { print("edited"); }');

      await Future<void>.delayed(Duration.zero);

      expect(
        session.openDocuments.get('lib/main.dart')?.text,
        'void main() { print("edited"); }',
      );
    });

    test('rejects attaching one controller to multiple paths', () async {
      await session.attachDocument('lib/main.dart', controller);

      await expectLater(
        session.attachDocument('lib/other.dart', controller),
        throwsStateError,
      );

      expect(session.openDocuments.isOpen('lib/main.dart'), isTrue);
      expect(session.openDocuments.isOpen('lib/other.dart'), isFalse);
    });

    test('refreshes snapshot with the latest controller content',
        () async {
      await session.attachDocument('lib/main.dart', controller);

      controller.replaceText('void main() { print("latest"); }');

      await session.refreshSnapshot();

      expect(
        session.snapshot.readFile('lib/main.dart'),
        'void main() { print("latest"); }',
      );
    });

    test('analyzes unsaved editor content through the session',
        () async {
      await session.attachDocument('lib/main.dart', controller);

      controller.replaceText(
        'void main() { missingCoordinatorFunction(); }',
      );

      await session.refreshSnapshot();

      final diagnostics = await session.analyzeFile(
        '/mobide/coordinator_test/lib/main.dart',
      );

      expect(
        diagnostics.any(
          (item) =>
              item.severity == DiagnosticSeverity.error &&
              item.message.contains('missingCoordinatorFunction') &&
              item.filePath == 'lib/main.dart',
        ),
        isTrue,
      );

      expect(
        await workspace.readFile('lib/main.dart'),
        'void main() {}',
        reason: 'Unsaved editor changes must not modify persisted files.',
      );
    });

    test('preserves attachment when closing a dirty document fails',
        () async {
      await session.attachDocument('lib/main.dart', controller);

      controller.replaceText('void main() { print("unsaved"); }');

      await expectLater(
        session.detachDocument('lib/main.dart'),
        throwsStateError,
      );

      expect(session.openDocuments.isOpen('lib/main.dart'), isTrue);

      controller.replaceText('void main() { print("still attached"); }');

      await session.refreshSnapshot();

      expect(
        session.snapshot.readFile('lib/main.dart'),
        'void main() { print("still attached"); }',
      );
    });

    test('marks the current document saved before detaching', () async {
      await session.attachDocument('lib/main.dart', controller);

      controller.replaceText('void main() { print("saved"); }');

      await session.markDocumentSaved('lib/main.dart');

      expect(session.openDocuments.isDirty('lib/main.dart'), isFalse);

      final closed = await session.detachDocument('lib/main.dart');

      expect(closed, isNotNull);
      expect(closed?.text, 'void main() { print("saved"); }');
      expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
    });

    test('discards changes and detaches the document when requested',
        () async {
      await session.attachDocument('lib/main.dart', controller);

      controller.replaceText('void main() { print("discard"); }');

      final closed = await session.detachDocument(
        'lib/main.dart',
        discardChanges: true,
      );

      expect(closed, isNotNull);
      expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
    });

    test('continues queued operations after an operation fails', () async {
      final failedExpectation = expectLater(
        session.markDocumentSaved('lib/missing.dart'),
        throwsStateError,
      );

      final nextOperation = session.attachDocument(
        'lib/main.dart',
        controller,
      );

      await failedExpectation;
      await nextOperation;

      expect(session.openDocuments.isOpen('lib/main.dart'), isTrue);
      expect(
        session.openDocuments.get('lib/main.dart')?.text,
        'void main() {}',
      );
    });

          test(
        'preserves the latest document and allows reattachment after external controller disposal',
        () async {
          await session.attachDocument('lib/main.dart', controller);

          const finalText = 'void main() { print("final"); }';
          controller.replaceText(finalText);

          await controller.dispose();
            controllerDisposed = true;
          await session.refreshSnapshot();

          expect(
            session.openDocuments.get('lib/main.dart')?.text,
            finalText,
          );

          final replacement = EditorController(
            document: session.openDocuments.get('lib/main.dart')!,
          );

          await session.attachDocument('lib/main.dart', replacement);

          expect(session.openDocuments.isOpen('lib/main.dart'), isTrue);

          await session.dispose();
          await replacement.dispose();
        },
      );

test('does not synchronize controller changes after disposal',
        () async {
      await session.attachDocument('lib/main.dart', controller);

      await session.dispose();

      controller.replaceText('void main() { print("after dispose"); }');

      expect(
        session.openDocuments.get('lib/main.dart')?.text,
        'void main() {}',
      );
    });

    test('shares one cleanup operation across concurrent dispose calls',
        () async {
      final firstDispose = session.dispose();
      final secondDispose = session.dispose();

      expect(identical(firstDispose, secondDispose), isTrue);

      await Future.wait([firstDispose, secondDispose]);

      expect(session.isDisposed, isTrue);
    });

    test('rejects analysis operations after disposal', () async {
      await session.dispose();

      expect(session.isDisposed, isTrue);

      await expectLater(
        session.analyzeWorkspace(),
        throwsStateError,
      );
    });

    test('analyzeWorkspace publishes complete diagnostics', () async {
      await session.attachDocument('lib/main.dart', controller);
      controller.replaceText(
        'void main() { missingPublishedFunction(); }',
      );

      final streamResult = session.diagnosticsStream
          .firstWhere(
            (items) => items.any(
              (item) => item.message.contains('missingPublishedFunction'),
            ),
          )
          .timeout(const Duration(seconds: 15));

      final diagnostics = await session.analyzeWorkspace();
      final published = await streamResult;

      expect(
        diagnostics.any(
          (item) => item.message.contains('missingPublishedFunction'),
        ),
        isTrue,
      );
      expect(published, session.diagnostics);
    });

    test('automatically analyzes editor changes', () async {
      await session.attachDocument('lib/main.dart', controller);

      final published = session.diagnosticsStream
          .firstWhere(
            (items) => items.any(
              (item) =>
                  item.filePath == 'lib/main.dart' &&
                  item.message.contains('missingAutomaticFunction'),
            ),
          )
          .timeout(const Duration(seconds: 15));

      controller.replaceText(
        'void main() { missingAutomaticFunction(); }',
      );

      final diagnostics = await published;
      expect(
        diagnostics.any(
          (item) => item.message.contains('missingAutomaticFunction'),
        ),
        isTrue,
      );
    });

    test('reanalyzes importing files after dependency changes', () async {
      await workspace.writeFile(
        'lib/helper.dart',
        'class Helper { String value() => "ok"; }',
      );
      await workspace.writeFile(
        'lib/main.dart',
        "import 'helper.dart'; void main() { Helper().value(); }",
      );

      await session.analyzeWorkspace();
      expect(
        session.diagnostics.where(
          (item) =>
              item.filePath == 'lib/main.dart' &&
              item.severity == DiagnosticSeverity.error,
        ),
        isEmpty,
      );

      final updatedDiagnostics = session.diagnosticsStream
          .firstWhere(
            (items) => items.any(
              (item) =>
                  item.filePath == 'lib/main.dart' &&
                  item.severity == DiagnosticSeverity.error,
            ),
          )
          .timeout(const Duration(seconds: 15));

      await workspace.writeFile(
        'lib/helper.dart',
        'class Helper {}',
      );
      await session.refreshSnapshot();

      final diagnostics = await updatedDiagnostics;
      expect(
        diagnostics.any(
          (item) =>
              item.filePath == 'lib/main.dart' &&
              item.severity == DiagnosticSeverity.error,
        ),
        isTrue,
      );
    });

    test('removes stale diagnostics after deleting a Dart file', () async {
      await workspace.writeFile(
        'lib/main.dart',
        'void main() { missingDeletionSentinel(); }',
      );
      await workspace.writeFile(
        'lib/broken.dart',
        'void broken() { missingDeleteFunction(); }',
      );

      await session.analyzeWorkspace();
      expect(
        session.diagnostics.any(
          (item) => item.filePath == 'lib/broken.dart',
        ),
        isTrue,
      );

      final cleanedDiagnostics = session.diagnosticsStream
          .firstWhere(
            (items) =>
              items.any(
                (item) => item.message.contains('missingDeletionSentinel'),
              ) &&
              items.every(
                (item) => item.filePath != 'lib/broken.dart',
              ),
          )
          .timeout(const Duration(seconds: 15));

      expect(await workspace.deleteFile('lib/broken.dart'), isTrue);
      await session.refreshSnapshot();

      final diagnostics = await cleanedDiagnostics;
      expect(
        diagnostics.any(
          (item) => item.filePath == 'lib/broken.dart',
        ),
        isFalse,
      );
    });
  });
}
