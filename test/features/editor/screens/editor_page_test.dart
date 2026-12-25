import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobide/l10n/generated/app_localizations.dart';
import 'package:mobide/features/editor/screens/editor_page.dart';
import 'package:mobide/features/projects/application/saf_project_session.dart';
import 'package:mobide/features/projects/data/saf_project_repository.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

void main() {
  testWidgets(
    'preserves Explorer dock position and width when closed and reopened',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fileSystem = MemoryWorkspaceFileSystem(
        initialFiles: {
          'lib/main.dart': 'void main() {}',
        },
      );

      final session = SafProjectSession(
        project: SafProjectRecord(
          name: 'MobIDE Test',
          uri: 'content://mobide/test',
          lastOpenedAt: DateTime(2026, 1, 1),
          hasAccess: true,
        ),
        workspace: EditorWorkspace(
          id: 'editor-page-test',
          rootPath: 'content://mobide/test',
          fileSystem: fileSystem,
        ),
      );
      addTearDown(() => session.close(discardChanges: true));

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: EditorPage(
            session: session,
            initialPath: 'lib/main.dart',
            initialDocument: const EditorDocument(
              id: 'editor-page-test:lib/main.dart',
              text: 'void main() {}',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final explorerButton = find.byTooltip('Project files');
      expect(explorerButton, findsOneWidget);

      await tester.tap(explorerButton);
      await tester.pumpAndSettle();

      final explorerArea = find.byKey(
        const ValueKey('explorer-panel-area'),
      );
      final dockArea = find.byKey(
        const ValueKey('explorer-panel-dock-area'),
      );
      final resizeHandle = find.byKey(
        const ValueKey('explorer-panel-resize-horizontal'),
      );

      expect(explorerArea, findsOneWidget);
      expect(dockArea, findsOneWidget);
      expect(resizeHandle, findsOneWidget);

      final initialWidth = tester.getSize(explorerArea).width;

      await tester.drag(resizeHandle, const Offset(60, 0));
      await tester.pumpAndSettle();

      final resizedWidth = tester.getSize(explorerArea).width;
      expect(resizedWidth, greaterThan(initialWidth));

      final moveHandle = find.byKey(
        const ValueKey('explorer-panel-move-handle'),
      );
      final dockRect = tester.getRect(dockArea);
      final gesture = await tester.startGesture(
        tester.getCenter(moveHandle),
      );

      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveTo(
        Offset(dockRect.right - 8, dockRect.center.dy),
      );
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      final movedRect = tester.getRect(explorerArea);
      expect(movedRect.right, closeTo(dockRect.right, 0.1));

      final savedLeft = movedRect.left;
      final savedWidth = tester.getSize(explorerArea).width;

      await tester.tap(explorerButton);
      await tester.pumpAndSettle();
      expect(explorerArea, findsNothing);

      await tester.tap(explorerButton);
      await tester.pumpAndSettle();

      expect(explorerArea, findsOneWidget);
      expect(tester.getRect(explorerArea).left, closeTo(savedLeft, 0.1));
      expect(
        tester.getSize(explorerArea).width,
        closeTo(savedWidth, 0.1),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'protects edited scratch document until save-as or explicit discard',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const EditorPage(),
                      ),
                    );
                  },
                  child: const Text('Open editor'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();

      final editorField = find.byType(TextField);
      expect(editorField, findsOneWidget);

      await tester.enterText(
        editorField,
        'void main() { print("scratch edited"); }',
      );
      await tester.pump();

      // Saving a pathless scratch document must not silently exit.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Unsaved changes'), findsOneWidget);
      await tester.tap(find.text('Save and exit'));
      await tester.pumpAndSettle();

      expect(
        find.text('Save the temporary document with Save As before exiting.'),
        findsOneWidget,
      );
      expect(find.byType(EditorPage), findsOneWidget);

      // Explicit discard is allowed to close the editor.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Unsaved changes'), findsOneWidget);
      await tester.tap(find.text('Discard changes'));
      await tester.pumpAndSettle();

      expect(find.byType(EditorPage), findsNothing);
      expect(find.text('Open editor'), findsOneWidget);
    },
  );
}
