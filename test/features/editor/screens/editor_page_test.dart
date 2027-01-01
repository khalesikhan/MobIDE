import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:mobide/features/projects/application/saf_project_controller.dart';
import 'package:mobide/features/projects/data/saf_workspace_gateway.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobide/l10n/generated/app_localizations.dart';
import 'package:mobide/features/editor/screens/editor_page.dart';
import 'package:mobide/features/projects/application/saf_file_manager_service.dart';
import 'package:mobide/features/editor/widgets/project_file_browser.dart';
import 'package:mobide/features/editor/data/saf_editor_file_operations.dart';
import 'package:mobide/features/editor/application/workspace_editor_session.dart';
import 'package:mobide/features/projects/application/saf_project_session.dart';
import 'package:mobide/features/projects/data/saf_project_repository.dart';
import 'package:mobide/features/projects/data/saf_workspace_file_system.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

void main() {
  Finder explorerText(String value) => find.descendant(
        of: find.byType(ProjectFileBrowser),
        matching: find.text(value),
      );


  testWidgets(
    'closes a general workspace session when its EditorPage is disposed',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'editor-page-owned-session-dispose-test',
      );

      expect(session.documentSession.isClosed, isFalse);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();

      expect(session.documentSession.isClosed, isTrue);
    },
  );

  testWidgets(
    'does not close an externally supplied project session on dispose',
    (tester) async {
      final session = SafProjectSession(
        project: SafProjectRecord(
          displayName: 'MobIDE Test',
          uri: 'content://mobide/injected-session',
          lastOpenedAt: DateTime(2026, 1, 1),
          hasAccess: true,
        ),
        workspace: EditorWorkspace(
          id: 'editor-page-injected-session-dispose-test',
          rootPath: 'content://mobide/injected-session',
          fileSystem: MemoryWorkspaceFileSystem(
            initialFiles: {'lib/main.dart': 'void main() {}'},
          ),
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
              id: 'editor-page-injected-session-dispose-test:lib/main.dart',
              text: 'void main() {}',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(session.documentSession.isClosed, isFalse);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();

      expect(session.documentSession.isClosed, isFalse);
    },
  );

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
          displayName: 'MobIDE Test',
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

  testWidgets(
    'attaches a general workspace and lazily loads Explorer directories',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway();
      final controller = SafProjectController(
        repository: SafProjectRepository(
          gateway: gateway,
          preferences: _EditorPageMemoryPreferences(),
        ),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: EditorPage(workspaceController: controller),
        ),
      );

      await tester.tap(find.byTooltip('Open Folder'));
      await tester.pumpAndSettle();

      expect(find.text('README.md'), findsOneWidget);
      expect(find.text('lib'), findsOneWidget);
      expect(find.text('empty'), findsOneWidget);
      expect(find.text('main.dart'), findsNothing);
      expect(gateway.listedDirectories, ['']);

      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();

      expect(find.text('main.dart'), findsOneWidget);
      expect(gateway.listedDirectories, contains('lib'));
      expect(find.text('empty'), findsOneWidget);
    },
  );



  testWidgets(
    'preserves edited scratch document when attaching a workspace',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway();
      final session = WorkspaceEditorSession(
        workspace: EditorWorkspace(
          id: 'attach-workspace-preserves-scratch-ui-test',
          rootPath: _EditorPageWorkspaceGateway.rootUri,
          fileSystem: SafWorkspaceFileSystem(
            rootUri: _EditorPageWorkspaceGateway.rootUri,
            gateway: gateway,
          ),
        ),
        fileOperations: SafEditorFileOperations(
          SafFileManagerService(
            rootUri: _EditorPageWorkspaceGateway.rootUri,
            gateway: gateway,
          ),
        ),
      );
      final controller = _EditorPageSessionController(session);
      addTearDown(() => session.close(discardChanges: true));
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: EditorPage(workspaceController: controller),
        ),
      );

      const scratchText = 'void main() { print("scratch before attach"); }';
      final editorField = find.byType(TextField).first;
      await tester.enterText(editorField, scratchText);
      await tester.pump();

      expect(session.openDocuments.documentsByPath, isEmpty);

      await tester.tap(find.byTooltip('Open Folder'));
      await tester.pumpAndSettle();

      expect(find.byType(ProjectFileBrowser), findsOneWidget);
      expect(find.text('README.md'), findsOneWidget);
      expect(
        tester.widget<TextField>(editorField).controller?.text,
        scratchText,
      );
      expect(session.openDocuments.documentsByPath, isEmpty);

      const updatedScratchText =
          'void main() { print("scratch after attach"); }';
      await tester.enterText(editorField, updatedScratchText);
      await tester.pump();

      expect(
        tester.widget<TextField>(editorField).controller?.text,
        updatedScratchText,
      );
      expect(session.openDocuments.documentsByPath, isEmpty);
    },
  );

  testWidgets(
    'keeps Explorer file actions disabled without file operations',
    (tester) async {
      final session = WorkspaceEditorSession(
        workspace: EditorWorkspace(
          id: 'editor-page-no-file-operations-test',
          rootPath: 'memory://workspace',
          fileSystem: MemoryWorkspaceFileSystem(
            initialFiles: {
              'README.md': '# Workspace',
            },
          ),
        ),
      );
      final controller = _EditorPageSessionController(session);

      addTearDown(() => session.close(discardChanges: true));
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: EditorPage(workspaceController: controller),
        ),
      );

      await tester.tap(find.byTooltip('Open Folder'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('README.md'));
      await tester.pumpAndSettle();

      const actionTooltips = [
        'New file',
        'New folder',
        'Rename',
        'Copy',
        'Move',
        'Delete',
      ];

      for (final tooltip in actionTooltips) {
        final button = tester.widget<IconButton>(
          find.byWidgetPredicate(
            (widget) =>
                widget is IconButton && widget.tooltip == tooltip,
          ),
        );
        expect(
          button.onPressed,
          isNull,
          reason: '$tooltip must stay disabled without file operations.',
        );
      }
    },
  );

  testWidgets(
    'explains that Save As needs file operations in a read-only workspace',
    (tester) async {
      final session = WorkspaceEditorSession(
        workspace: EditorWorkspace(
          id: 'editor-page-read-only-save-as-test',
          rootPath: 'memory://workspace',
          fileSystem: MemoryWorkspaceFileSystem(
            initialFiles: {'README.md': '# Workspace'},
          ),
        ),
      );
      final controller = _EditorPageSessionController(session);
      addTearDown(() => session.close(discardChanges: true));
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: EditorPage(workspaceController: controller),
        ),
      );

      await tester.tap(find.byTooltip('Open Folder'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).first,
        'void main() { print("read only scratch"); }',
      );
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save and exit'));
      await tester.pumpAndSettle();

      expect(
        find.text('Save the temporary document with Save As before exiting.'),
        findsOneWidget,
      );
      expect(find.byType(EditorPage), findsOneWidget);
    },
  );

  testWidgets(
    'enables Explorer file actions only after selecting a node',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway();
      final session = WorkspaceEditorSession(
        workspace: EditorWorkspace(
          id: 'editor-page-toolbar-test',
          rootPath: _EditorPageWorkspaceGateway.rootUri,
          fileSystem: MemoryWorkspaceFileSystem(
            initialFiles: {
              'README.md': '# Workspace',
              'lib/main.dart': 'void main() {}',
            },
          ),
        ),
        fileOperations: SafEditorFileOperations(
          SafFileManagerService(
            rootUri: _EditorPageWorkspaceGateway.rootUri,
            gateway: gateway,
          ),
        ),
      );
      final controller = _EditorPageSessionController(session);

      addTearDown(() => session.close(discardChanges: true));
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: EditorPage(workspaceController: controller),
        ),
      );

      await tester.tap(find.byTooltip('Open Folder'));
      await tester.pumpAndSettle();

      IconButton actionButton(String tooltip) {
        return tester.widget<IconButton>(
          find.byWidgetPredicate(
            (widget) => widget is IconButton && widget.tooltip == tooltip,
          ),
        );
      }

      const actionTooltips = [
        'New file',
        'New folder',
        'Rename',
        'Copy',
        'Move',
        'Delete',
      ];

      for (final tooltip in actionTooltips) {
        final shouldBeEnabledBeforeSelection =
            tooltip == 'New file' || tooltip == 'New folder';
        expect(
          actionButton(tooltip).onPressed,
          shouldBeEnabledBeforeSelection ? isNotNull : isNull,
          reason: shouldBeEnabledBeforeSelection
              ? '$tooltip must be enabled at the workspace root.'
              : '$tooltip must be disabled before selecting a node.',
        );
      }

      await tester.tap(explorerText('README.md'));
      await tester.pumpAndSettle();

      for (final tooltip in actionTooltips) {
        expect(
          actionButton(tooltip).onPressed,
          isNotNull,
          reason: '$tooltip must be enabled after selecting a node.',
        );
      }

      await tester.tap(find.byTooltip('Select multiple items'));
      await tester.pumpAndSettle();

      for (final tooltip in actionTooltips) {
        expect(
          actionButton(tooltip).onPressed,
          isNull,
          reason: '$tooltip must be disabled when multi-selection is empty.',
        );
      }

      await tester.tap(explorerText('README.md'));
      await tester.pumpAndSettle();

      for (final tooltip in actionTooltips) {
        expect(
          actionButton(tooltip).onPressed,
          tooltip == 'New file' || tooltip == 'New folder'
              ? isNull
              : isNotNull,
          reason: '$tooltip must follow multi-selection action rules.',
        );
      }

      await tester.tap(find.byTooltip('Exit multiple selection'));
      await tester.pumpAndSettle();

      for (final tooltip in actionTooltips) {
        expect(
          actionButton(tooltip).onPressed,
          isNotNull,
          reason: '$tooltip must be enabled again after exiting multi-selection.',
        );
      }
    },
  );


  testWidgets(
    'selects and confirms a Copy destination from the Explorer',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'copy-destination-test',
      );

      await tester.tap(explorerText('README.md'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Copy'));
      await tester.pumpAndSettle();

      expect(find.text('Select destination folder'), findsOneWidget);

      await tester.tap(explorerText('empty'));
      await tester.pumpAndSettle();

      final browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.destinationSelection, isTrue);
      expect(browser.destinationPath, 'empty');

      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      expect(find.text('Select destination folder'), findsNothing);

      final rootEntries = await session.listDirectory();
      final destinationEntries = await session.listDirectory('empty');

      expect(
        rootEntries.any((entry) => entry.path == 'README.md'),
        isTrue,
      );
      expect(
        destinationEntries.any((entry) => entry.path == 'empty/README.md'),
        isTrue,
      );
    },
  );

  testWidgets(
    'allows selecting workspace root and cancelling destination selection',
    (tester) async {
      await _pumpGeneralWorkspaceEditor(tester, 'root-destination-test');

      await tester.tap(explorerText('README.md'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Move'));
      await tester.pumpAndSettle();

      await tester.tap(explorerText('Workspace root'));
      await tester.pumpAndSettle();

      var browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.destinationPath, '');

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.destinationSelection, isFalse);
      expect(find.text('Select destination folder'), findsNothing);
    },
  );

  testWidgets(
    'rejects selecting the source folder as its own Move destination',
    (tester) async {
      await _pumpGeneralWorkspaceEditor(tester, 'invalid-destination-test');

      await tester.longPress(explorerText('lib'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Move'));
      await tester.pumpAndSettle();

      expect(find.text('Select destination folder'), findsOneWidget);

      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'A folder cannot be copied or moved into itself or one of its subfolders.',
        ),
        findsOneWidget,
      );

      final browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.destinationPath, isNull);

      final confirmButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Use this folder'),
      );
      expect(confirmButton.onPressed, isNull);
    },
  );

  testWidgets(
    'renaming a selected workspace file updates Explorer selection',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway();
      final session = WorkspaceEditorSession(
        workspace: EditorWorkspace(
          id: 'editor-page-path-change-test',
          rootPath: _EditorPageWorkspaceGateway.rootUri,
          fileSystem: MemoryWorkspaceFileSystem(
            initialFiles: {
              'README.md': '# Workspace',
              'lib/main.dart': 'void main() {}',
            },
          ),
        ),
        fileOperations: SafEditorFileOperations(
          SafFileManagerService(
            rootUri: _EditorPageWorkspaceGateway.rootUri,
            gateway: gateway,
          ),
        ),
      );
      final controller = _EditorPageSessionController(session);

      addTearDown(() => session.close(discardChanges: true));
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: EditorPage(workspaceController: controller),
        ),
      );

      await tester.tap(find.byTooltip('Open Folder'));
      await tester.pumpAndSettle();
      expect(find.text('README.md'), findsOneWidget);

      await tester.longPress(explorerText('README.md'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);

      await session.rename('README.md', 'NOTES.md');
      await tester.pumpAndSettle();

      expect(find.text('NOTES.md'), findsOneWidget);
      expect(find.text('README.md'), findsNothing);

      final browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.selectedPath, 'NOTES.md');
    },
  );


  testWidgets(
    'creates a file at workspace root without an Explorer selection',
    (tester) async {
      await _pumpGeneralWorkspaceEditor(
        tester,
        'create-root-file-without-selection-test',
      );

      await tester.tap(find.byTooltip('New file'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'Name',
      );
      expect(nameField, findsOneWidget);

      await tester.enterText(nameField, 'root_notes.txt');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(explorerText('root_notes.txt'), findsOneWidget);
      final browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.selectedPath, 'root_notes.txt');
    },
  );

  testWidgets(
    'creates a folder at workspace root without an Explorer selection',
    (tester) async {
      await _pumpGeneralWorkspaceEditor(
        tester,
        'create-root-folder-without-selection-test',
      );

      await tester.tap(find.byTooltip('New folder'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'Name',
      );
      expect(nameField, findsOneWidget);

      await tester.enterText(nameField, 'root_features');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(explorerText('root_features'), findsOneWidget);
      final browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.selectedPath, 'root_features');
    },
  );

  testWidgets(
    'creates a file inside the selected Explorer folder',
    (tester) async {
      await _pumpGeneralWorkspaceEditor(tester, 'create-file-in-folder-test');
      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New file'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      expect(nameField, findsOneWidget);
      await tester.enterText(nameField, 'notes.txt');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(find.text('notes.txt'), findsOneWidget);
      final browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.selectedPath, 'lib/notes.txt');
    },
  );

  testWidgets(
    'creates a nested folder inside the selected Explorer folder',
    (tester) async {
      await _pumpGeneralWorkspaceEditor(
        tester,
        'create-folder-in-folder-test',
      );
      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New folder'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      expect(nameField, findsOneWidget);
      await tester.enterText(nameField, 'features');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(find.text('features'), findsOneWidget);
      final browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.selectedPath, 'lib/features');
    },
  );

  testWidgets(
    'creates a file in the parent folder when a file is selected',
    (tester) async {
      await _pumpGeneralWorkspaceEditor(
        tester,
        'create-file-from-file-selection-test',
      );
      await tester.tap(explorerText('README.md'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New file'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      expect(nameField, findsOneWidget);
      await tester.enterText(nameField, 'draft.txt');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(find.text('draft.txt'), findsOneWidget);
      final browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.selectedPath, 'draft.txt');
    },
  );



  testWidgets('cancels a multi-selection Move destination', (tester) async {
    final session = await _pumpGeneralWorkspaceEditor(
      tester,
      'cancel-multi-move-destination-ui-test',
    );

    await tester.tap(find.byTooltip('Select multiple items'));
    await tester.pumpAndSettle();
    await tester.tap(explorerText('README.md'));
    await tester.tap(explorerText('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Move'));
    await tester.pumpAndSettle();

    expect(find.text('Select destination folder'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    final browser = tester.widget<ProjectFileBrowser>(
      find.byType(ProjectFileBrowser),
    );
    expect(browser.destinationSelection, isFalse);
    expect(browser.multiSelectionMode, isFalse);
    expect(browser.multiSelectedPaths, isEmpty);
    expect(find.text('Select destination folder'), findsNothing);

    final rootEntries = await session.listDirectory();
    final destinationEntries = await session.listDirectory('empty');
    expect(
      rootEntries.map((entry) => entry.path),
      containsAll(['README.md', 'lib']),
    );
    expect(destinationEntries, isEmpty);
  });

  testWidgets(
    'shows partial multi-move errors after refreshing successful moves',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway()
        ..failCopyAtPath = 'lib';
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'partial-multi-move-error-ui-test',
        gateway: gateway,
      );

      await tester.tap(find.byTooltip('Select multiple items'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('README.md'));
      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Move'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('empty'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      final rootEntries = await session.listDirectory();
      final destinationEntries = await session.listDirectory('empty');
      expect(rootEntries.map((entry) => entry.path), contains('lib'));
      expect(
        rootEntries.map((entry) => entry.path),
        isNot(contains('README.md')),
      );
      expect(
        destinationEntries.map((entry) => entry.path),
        contains('empty/README.md'),
      );
      expect(find.byType(SnackBar), findsOneWidget);

      final browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.destinationSelection, isFalse);
      expect(browser.multiSelectionMode, isFalse);
      expect(browser.multiSelectedPaths, isEmpty);
    },
  );

  testWidgets('moves multiple selected files and folders together',
      (tester) async {
    final session = await _pumpGeneralWorkspaceEditor(
      tester,
      'move-multiple-items-ui-test',
    );

    await tester.tap(find.byTooltip('Select multiple items'));
    await tester.pumpAndSettle();

    await tester.tap(explorerText('README.md'));
    await tester.tap(explorerText('lib'));
    await tester.pumpAndSettle();

    final selectedBrowser = tester.widget<ProjectFileBrowser>(
      find.byType(ProjectFileBrowser),
    );
    expect(selectedBrowser.multiSelectionMode, isTrue);
    expect(
      selectedBrowser.multiSelectedPaths,
      containsAll(<String>{'README.md', 'lib'}),
    );

    await tester.tap(find.byTooltip('Move'));
    await tester.pumpAndSettle();

    await tester.tap(explorerText('empty'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this folder'));
    await tester.pumpAndSettle();

    final rootEntries = await session.listDirectory();
    final destinationEntries = await session.listDirectory('empty');
    final movedFolderEntries = await session.listDirectory('empty/lib');

    expect(rootEntries.any((entry) => entry.path == 'README.md'), isFalse);
    expect(rootEntries.any((entry) => entry.path == 'lib'), isFalse);
    expect(
      destinationEntries.any((entry) => entry.path == 'empty/README.md'),
      isTrue,
    );
    expect(
      movedFolderEntries.any(
        (entry) => entry.path == 'empty/lib/main.dart',
      ),
      isTrue,
    );

    final browser = tester.widget<ProjectFileBrowser>(
      find.byType(ProjectFileBrowser),
    );
    expect(browser.multiSelectionMode, isFalse);
    expect(browser.multiSelectedPaths, isEmpty);
  });
  testWidgets(
    'preserves a dirty open document during multi-selection Move',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'multi-move-dirty-document-ui-test',
      );

      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('main.dart'));
      await tester.pumpAndSettle();

      const dirtyText = 'void main() { print("dirty before multi move"); }';
      final editorField = find.byType(TextField).first;
      await tester.enterText(editorField, dirtyText);
      await tester.pump();

      final originalDocument = session.openDocuments.get('lib/main.dart');
      expect(originalDocument, isNotNull);
      expect(session.isDirty('lib/main.dart'), isTrue);

      await tester.tap(find.byTooltip('Select multiple items'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('README.md'));
      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Move'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('empty'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      const movedPath = 'empty/lib/main.dart';
      final movedDocument = session.openDocuments.get(movedPath);

      expect(movedDocument, same(originalDocument));
      expect(movedDocument?.text, dirtyText);
      expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
      expect(session.isDirty(movedPath), isTrue);
      expect(
        tester.widget<TextField>(find.byType(TextField).first)
            .controller?.text,
        dirtyText,
      );

      await tester.tap(find.byTooltip('Save file'));
      await tester.pumpAndSettle();

      expect(await session.workspace.readFile(movedPath), dirtyText);
      expect(session.isDirty(movedPath), isFalse);
      expect(session.openDocuments.get(movedPath), same(originalDocument));
    },
  );

  testWidgets(
    'copies multiple same-named files with unique names',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'copy-multiple-same-named-files-ui-test',
      );
      await session.createFile(
        'lib',
        'README.md',
        content: '# Nested README',
      );

      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Select multiple items'));
      await tester.pumpAndSettle();

      final matchingFiles = explorerText('README.md');
      expect(matchingFiles, findsNWidgets(2));
      await tester.tap(matchingFiles.first);
      await tester.tap(matchingFiles.last);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Copy'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('empty'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      final copiedEntries = await session.listDirectory('empty');
      final copiedNames = copiedEntries.map((entry) => entry.name).toSet();
      expect(
        copiedNames,
        containsAll(<String>{
          'README.md',
          'README_copy_01.md',
        }),
      );
      expect(
        await session.workspace.readFile('empty/README.md'),
        '# Nested README',
      );
      expect(
        await session.workspace.readFile('empty/README_copy_01.md'),
        '# Workspace',
      );

      final browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.multiSelectionMode, isFalse);
      expect(browser.multiSelectedPaths, isEmpty);
    },
  );


  testWidgets(
    'renames multiple selected files and folders with numbered names',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'rename-multiple-items-ui-test',
      );

      await tester.tap(find.byTooltip('Select multiple items'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('README.md'));
      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Rename'));
      await tester.pumpAndSettle();
      expect(find.text('Batch rename'), findsOneWidget);

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'Base name for selected items',
      );
      expect(nameField, findsOneWidget);
      await tester.enterText(nameField, 'bundle');
      await tester.tap(find.text('Rename').last);
      await tester.pumpAndSettle();

      final rootEntries = await session.listDirectory();
      expect(
        rootEntries.map((entry) => entry.path),
        containsAll(<String>{'bundle_01.md', 'bundle_02'}),
      );
      expect(
        rootEntries.map((entry) => entry.path),
        isNot(contains('README.md')),
      );
      expect(
        rootEntries.map((entry) => entry.path),
        isNot(contains('lib')),
      );

      final renamedFolderEntries = await session.listDirectory('bundle_02');
      expect(
        renamedFolderEntries.any(
          (entry) => entry.path == 'bundle_02/main.dart',
        ),
        isTrue,
      );

      final browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.multiSelectionMode, isFalse);
      expect(browser.multiSelectedPaths, isEmpty);
    },
  );

  testWidgets(
    'deletes multiple selected items and reports partial failures',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway()
        ..failDeleteUri = '${_EditorPageWorkspaceGateway.rootUri}/lib';
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'delete-multiple-items-partial-ui-test',
        gateway: gateway,
      );

      await tester.tap(find.byTooltip('Select multiple items'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('README.md'));
      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this item?'), findsOneWidget);
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      final rootEntries = await session.listDirectory();
      expect(
        rootEntries.any((entry) => entry.path == 'README.md'),
        isFalse,
      );
      expect(
        rootEntries.any((entry) => entry.path == 'lib'),
        isTrue,
      );

      final remainingFolderEntries = await session.listDirectory('lib');
      expect(
        remainingFolderEntries.any(
          (entry) => entry.path == 'lib/main.dart',
        ),
        isTrue,
      );
      expect(find.byType(SnackBar), findsOneWidget);

      final browser = tester.widget<ProjectFileBrowser>(
        find.byType(ProjectFileBrowser),
      );
      expect(browser.multiSelectionMode, isFalse);
      expect(browser.multiSelectedPaths, isEmpty);
    },
  );

  testWidgets('copies a selected file to an Explorer destination',
      (tester) async {
    final session = await _pumpGeneralWorkspaceEditor(
      tester,
      'copy-file-ui-test',
    );

    await tester.tap(explorerText('README.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copy'));
    await tester.pumpAndSettle();

    await tester.tap(explorerText('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this folder'));
    await tester.pumpAndSettle();

    final rootEntries = await session.listDirectory();
    final libEntries = await session.listDirectory('lib');
    expect(rootEntries.any((entry) => entry.path == 'README.md'), isTrue);
    expect(libEntries.any((entry) => entry.path == 'lib/README.md'), isTrue);
  });

  testWidgets('copies a folder recursively to an Explorer destination',
      (tester) async {
    final session = await _pumpGeneralWorkspaceEditor(
      tester,
      'copy-folder-ui-test',
    );

    await tester.longPress(explorerText('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy').last);
    await tester.pumpAndSettle();

    await tester.tap(explorerText('empty'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this folder'));
    await tester.pumpAndSettle();

    final copiedEntries = await session.listDirectory('empty/lib');
    expect(
      copiedEntries.any((entry) => entry.path == 'empty/lib/main.dart'),
      isTrue,
    );

    final originalEntries = await session.listDirectory('lib');
    expect(
      originalEntries.any((entry) => entry.path == 'lib/main.dart'),
      isTrue,
    );
  });

  testWidgets('moves a selected file to an Explorer destination',
      (tester) async {
    final session = await _pumpGeneralWorkspaceEditor(
      tester,
      'move-file-ui-test',
    );

    await tester.tap(explorerText('README.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Move'));
    await tester.pumpAndSettle();

    await tester.tap(explorerText('empty'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this folder'));
    await tester.pumpAndSettle();

    final rootEntries = await session.listDirectory();
    final destinationEntries = await session.listDirectory('empty');

    expect(rootEntries.any((entry) => entry.path == 'README.md'), isFalse);
    expect(
      destinationEntries.any((entry) => entry.path == 'empty/README.md'),
      isTrue,
    );

    final browser = tester.widget<ProjectFileBrowser>(
      find.byType(ProjectFileBrowser),
    );
    expect(browser.selectedPath, 'empty/README.md');
  });

  testWidgets('moves a folder recursively to an Explorer destination',
      (tester) async {
    final session = await _pumpGeneralWorkspaceEditor(
      tester,
      'move-folder-ui-test',
    );

    await tester.longPress(explorerText('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move').last);
    await tester.pumpAndSettle();

    await tester.tap(explorerText('empty'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this folder'));
    await tester.pumpAndSettle();

    final rootEntries = await session.listDirectory();
    final movedEntries = await session.listDirectory('empty/lib');

    expect(rootEntries.any((entry) => entry.path == 'lib'), isFalse);
    expect(
      movedEntries.any((entry) => entry.path == 'empty/lib/main.dart'),
      isTrue,
    );

    final browser = tester.widget<ProjectFileBrowser>(
      find.byType(ProjectFileBrowser),
    );
    expect(browser.selectedPath, 'empty/lib');
  });

  testWidgets(
    'keeps an open child document on its new path after moving its folder',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'move-open-folder-document-ui-test',
      );

      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('main.dart'));
      await tester.pumpAndSettle();

      expect(session.openDocuments.isOpen('lib/main.dart'), isTrue);

      await tester.longPress(explorerText('lib'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move').last);
      await tester.pumpAndSettle();

      await tester.tap(explorerText('empty'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      expect(session.openDocuments.isOpen('empty/lib/main.dart'), isTrue);
      expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);

      final editorField = find.byType(TextField).first;
      await tester.enterText(
        editorField,
        'void main() { print("moved folder save"); }',
      );
      await tester.pump();

      await tester.tap(find.byTooltip('Save file'));
      await tester.pumpAndSettle();

      expect(session.isDirty('empty/lib/main.dart'), isFalse);
      expect(session.openDocuments.isOpen('empty/lib/main.dart'), isTrue);
      expect(find.text('File saved.'), findsOneWidget);
    },
  );

  testWidgets(
  'preserves dirty open document when moving its parent folder',
  (tester) async {
    final session = await _pumpGeneralWorkspaceEditor(
      tester,
      'move-dirty-folder-document-ui-test',
    );

    await tester.tap(explorerText('lib'));
    await tester.pumpAndSettle();
    await tester.tap(explorerText('main.dart'));
    await tester.pumpAndSettle();

    const dirtyText = 'void main() { print("dirty before move"); }';
    final editorField = find.byType(TextField).first;
    await tester.enterText(editorField, dirtyText);
    await tester.pump();

    expect(session.isDirty('lib/main.dart'), isTrue);
    expect(session.openDocuments.get('lib/main.dart')?.text, dirtyText);

    await tester.longPress(explorerText('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move').last);
    await tester.pumpAndSettle();
    await tester.tap(explorerText('empty'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this folder'));
    await tester.pumpAndSettle();

    const movedPath = 'empty/lib/main.dart';
    final movedDocument = session.openDocuments.get(movedPath);
    expect(movedDocument, isNotNull);
    expect(movedDocument?.text, dirtyText);
    expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
    expect(session.isDirty(movedPath), isTrue);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller?.text,
      dirtyText,
    );

    await tester.tap(find.byTooltip('Save file'));
    await tester.pumpAndSettle();

    expect(await session.workspace.readFile(movedPath), dirtyText);
    expect(session.isDirty(movedPath), isFalse);
    expect(session.openDocuments.get(movedPath), same(movedDocument));
  },
);

testWidgets('renames a selected file from the Explorer toolbar',
      (tester) async {
    await _pumpGeneralWorkspaceEditor(tester, 'rename-file-ui-test');

    await tester.tap(explorerText('README.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Rename'));
    await tester.pumpAndSettle();

    final nameField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.hintText == 'Name',
    );
    expect(nameField, findsOneWidget);
    await tester.enterText(nameField, 'NOTES.md');
    await tester.tap(find.text('Rename').last);
    await tester.pumpAndSettle();

    expect(explorerText('NOTES.md'), findsOneWidget);
    expect(find.text('README.md'), findsNothing);
    final browser = tester.widget<ProjectFileBrowser>(
      find.byType(ProjectFileBrowser),
    );
    expect(browser.selectedPath, 'NOTES.md');
  });

  testWidgets('renames a folder and preserves its child files',
      (tester) async {
    await _pumpGeneralWorkspaceEditor(tester, 'rename-folder-ui-test');

    await tester.longPress(explorerText('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename').last);
    await tester.pumpAndSettle();

    final nameField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.hintText == 'Name',
    );
    expect(nameField, findsOneWidget);
    await tester.enterText(nameField, 'source');
    await tester.tap(find.text('Rename').last);
    await tester.pumpAndSettle();

    expect(find.text('source'), findsOneWidget);
    expect(find.text('lib'), findsNothing);

    await tester.tap(explorerText('source'));
    await tester.pumpAndSettle();
    expect(find.text('main.dart'), findsOneWidget);

    final browser = tester.widget<ProjectFileBrowser>(
      find.byType(ProjectFileBrowser),
    );
    expect(browser.selectedPath, 'source');
    expect(browser.selectedPath, isNot('lib'));
  });


  testWidgets(
    'preserves dirty open document when renaming its parent folder',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'rename-dirty-folder-document-ui-test',
      );

      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('main.dart'));
      await tester.pumpAndSettle();

      const dirtyText = 'void main() { print("dirty before rename"); }';
      final editorField = find.byType(TextField).first;
      await tester.enterText(editorField, dirtyText);
      await tester.pump();

      final originalDocument = session.openDocuments.get('lib/main.dart');
      expect(originalDocument, isNotNull);
      expect(session.isDirty('lib/main.dart'), isTrue);

      await tester.longPress(explorerText('lib'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename').last);
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      await tester.enterText(nameField, 'source');
      await tester.tap(find.text('Rename').last);
      await tester.pumpAndSettle();

      const renamedPath = 'source/main.dart';
      expect(session.openDocuments.get(renamedPath), same(originalDocument));
      expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);
      expect(session.openDocuments.get(renamedPath)?.text, dirtyText);
      expect(session.isDirty(renamedPath), isTrue);
      expect(
        tester.widget<TextField>(find.byType(TextField).first)
            .controller?.text,
        dirtyText,
      );

      await tester.tap(find.byTooltip('Save file'));
      await tester.pumpAndSettle();

      expect(await session.workspace.readFile(renamedPath), dirtyText);
      expect(session.isDirty(renamedPath), isFalse);
      expect(session.openDocuments.get(renamedPath), same(originalDocument));
    },
  );

  testWidgets(
    'keeps an open child document on its new path after renaming its folder',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'rename-open-folder-document-ui-test',
      );

      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();

      await tester.tap(explorerText('main.dart'));
      await tester.pumpAndSettle();

      expect(session.openDocuments.isOpen('lib/main.dart'), isTrue);

      await tester.longPress(explorerText('lib'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename').last);
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      await tester.enterText(nameField, 'source');
      await tester.tap(find.text('Rename').last);
      await tester.pumpAndSettle();

      expect(session.openDocuments.isOpen('source/main.dart'), isTrue);
      expect(session.openDocuments.isOpen('lib/main.dart'), isFalse);

      final editorField = find.byType(TextField).first;
      await tester.enterText(
        editorField,
        'void main() { print("renamed folder save"); }',
      );
      await tester.pump();

      await tester.tap(find.byTooltip('Save file'));
      await tester.pumpAndSettle();

      expect(session.isDirty('source/main.dart'), isFalse);
      expect(session.openDocuments.isOpen('source/main.dart'), isTrue);
      expect(find.text('File saved.'), findsOneWidget);
    },
  );

  testWidgets(
    'cancels Save As destination selection without changing the scratch document',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway();
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'save-as-cancel-destination-ui-test',
        gateway: gateway,
      );

      const scratchText = 'void main() { print("keep scratch"); }';
      await tester.enterText(find.byType(TextField).first, scratchText);
      await tester.pump();

      await tester.tap(find.byTooltip('Save as'));
      await tester.pumpAndSettle();

      expect(find.text('Select destination folder'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();

      expect(find.text(scratchText), findsOneWidget);
      expect(find.byTooltip('Save as'), findsOneWidget);
      expect(session.openDocuments.documentsByPath, isEmpty);
      expect(
        (await session.listDirectory()).map((entry) => entry.path),
        isNot(contains('scratch.dart')),
      );
    },
  );

  testWidgets(
    'cancels Save As filename dialog without creating a file',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway();
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'save-as-cancel-name-ui-test',
        gateway: gateway,
      );

      const scratchText = 'void main() { print("keep scratch"); }';
      await tester.enterText(find.byType(TextField).first, scratchText);
      await tester.pump();

      await tester.tap(find.byTooltip('Save as'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('Workspace root'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      expect(find.text('Save document as'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();

      expect(find.text(scratchText), findsOneWidget);
      expect(find.byTooltip('Save as'), findsOneWidget);
      expect(session.openDocuments.documentsByPath, isEmpty);
      expect(
        (await session.listDirectory()).map((entry) => entry.path),
        isNot(contains('scratch.dart')),
      );
    },
  );

  testWidgets(
    'saves the scratch document before exiting the editor',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway();
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'save-as-exit-ui-test',
        gateway: gateway,
      );

      const savedText = 'void main() { print("save before exit"); }';
      await tester.enterText(find.byType(TextField).first, savedText);
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Unsaved changes'), findsOneWidget);
      await tester.tap(find.text('Save and exit'));
      await tester.pumpAndSettle();

      expect(find.text('Select destination folder'), findsOneWidget);
      await tester.tap(explorerText('Workspace root'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      await tester.enterText(nameField, 'saved_before_exit.dart');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(
        await session.workspace.readFile('saved_before_exit.dart'),
        savedText,
      );
      expect(find.byType(EditorPage), findsNothing);
    },
  );

  testWidgets(
    'saves the scratch document as a file in a nested folder and keeps editing it',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'save-as-nested-folder-ui-test',
      );

      final editorField = find.byType(TextField).first;
      const savedText = 'void main() { print("saved from scratch"); }';
      await tester.enterText(editorField, savedText);
      await tester.pump();

      await tester.tap(find.byTooltip('Save as'));
      await tester.pumpAndSettle();

      expect(find.text('Select destination folder'), findsOneWidget);
      await tester.tap(explorerText('lib'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      expect(nameField, findsOneWidget);
      await tester.enterText(nameField, 'scratch.dart');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      const savedPath = 'lib/scratch.dart';
      expect(await session.workspace.readFile(savedPath), savedText);
      expect(session.openDocuments.isOpen(savedPath), isTrue);
      expect(session.isDirty(savedPath), isFalse);

      final adoptedDocument = session.openDocuments.get(savedPath);
      expect(adoptedDocument, isNotNull);
      expect(adoptedDocument!.id, 'mobide-welcome');
      expect(adoptedDocument.text, savedText);

      await tester.enterText(
        find.byType(TextField).first,
        'void main() { print("edited after save as"); }',
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Save file'));
      await tester.pumpAndSettle();

      expect(session.isDirty(savedPath), isFalse);
      expect(
        await session.workspace.readFile(savedPath),
        'void main() { print("edited after save as"); }',
      );
    },
  );

  testWidgets(
    'keeps edits made during Save As as dirty file changes',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway()
        ..createTextStarted = Completer<void>()
        ..createTextGate = Completer<void>();
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'save-as-concurrent-edit-ui-test',
        gateway: gateway,
      );

      const savedText = 'void main() { print("saved snapshot"); }';
      const newerText = 'void main() { print("newer edit"); }';

      await tester.enterText(find.byType(TextField).first, savedText);
      await tester.pump();
      await tester.tap(find.byTooltip('Save as'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('Workspace root'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      await tester.enterText(nameField, 'during_save.dart');
      await tester.tap(find.text('Create'));
      await tester.pump();
      await gateway.createTextStarted!.future;

      await tester.enterText(find.byType(TextField).first, newerText);
      await tester.pump();
      gateway.createTextGate!.complete();
      await tester.pumpAndSettle();

      const savedPath = 'during_save.dart';
      expect(await session.workspace.readFile(savedPath), savedText);
      expect(session.openDocuments.get(savedPath)?.text, newerText);
      expect(session.isDirty(savedPath), isTrue);

      await tester.tap(find.byTooltip('Save file'));
      await tester.pumpAndSettle();
      expect(await session.workspace.readFile(savedPath), newerText);
      expect(session.isDirty(savedPath), isFalse);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(EditorPage), findsNothing);
    },
  );

  testWidgets(
    'saves the scratch document at the workspace root',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'save-as-workspace-root-ui-test',
      );

      const savedText = 'void main() { print("root scratch"); }';
      await tester.enterText(find.byType(TextField).first, savedText);
      await tester.pump();

      await tester.tap(find.byTooltip('Save as'));
      await tester.pumpAndSettle();

      await tester.tap(explorerText('Workspace root'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      await tester.enterText(nameField, 'scratch.dart');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(await session.workspace.readFile('scratch.dart'), savedText);
      expect(session.openDocuments.isOpen('scratch.dart'), isTrue);
      expect(session.isDirty('scratch.dart'), isFalse);
    },
  );

  testWidgets(
    'creates a folder from Save As and saves the document inside it',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'save-as-create-folder-ui-test',
      );

      const savedText = 'void main() { print("inside new folder"); }';
      await tester.enterText(find.byType(TextField).first, savedText);
      await tester.pump();

      await tester.tap(find.byTooltip('Save as'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('New folder'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      await tester.enterText(nameField, 'created');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(explorerText('created'), findsOneWidget);

      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      await tester.enterText(nameField, 'scratch.dart');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      const savedPath = 'created/scratch.dart';
      expect(await session.workspace.readFile(savedPath), savedText);
      expect(session.openDocuments.isOpen(savedPath), isTrue);
      expect(session.isDirty(savedPath), isFalse);
    },
  );

  testWidgets(
    'keeps Save As available and saves another copy after the first save',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'save-as-repeat-ui-test',
      );

      const savedText = 'void main() { print("save as twice"); }';
      await tester.enterText(find.byType(TextField).first, savedText);
      await tester.pump();

      await tester.tap(find.byTooltip('Save as'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('Workspace root'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      await tester.enterText(nameField, 'first_copy.dart');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(
        await session.workspace.readFile('first_copy.dart'),
        savedText,
      );
      expect(find.byTooltip('Save as'), findsOneWidget);

      await tester.tap(find.byTooltip('Save as'));
      await tester.pumpAndSettle();

      expect(find.text('Select destination folder'), findsOneWidget);
      await tester.tap(explorerText('Workspace root'));
      await tester.pumpAndSettle();

      expect(find.text('Use this folder'), findsOneWidget);
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      expect(find.text('Save document as'), findsOneWidget);
      final secondNameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      await tester.enterText(secondNameField, 'second_copy.dart');
      await tester.tap(find.text('Create').last);
      await tester.pumpAndSettle();

      expect(
        await session.workspace.readFile('first_copy.dart'),
        savedText,
      );
      expect(
        await session.workspace.readFile('second_copy.dart'),
        savedText,
      );
      expect(session.openDocuments.isOpen('first_copy.dart'), isFalse);
      expect(session.openDocuments.isOpen('second_copy.dart'), isTrue);
      expect(session.isDirty('second_copy.dart'), isFalse);
      expect(find.byTooltip('Save as'), findsOneWidget);
    },
  );

  testWidgets(
    'preserves the scratch document when Save As file creation fails',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway()
        ..createTextError = StateError('create failed');
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'save-as-create-error-ui-test',
        gateway: gateway,
      );

      const scratchText = 'void main() { print("preserve after failure"); }';
      await tester.enterText(find.byType(TextField).first, scratchText);
      await tester.pump();

      await tester.tap(find.byTooltip('Save as'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('Workspace root'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      await tester.enterText(nameField, 'failed_save.dart');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(find.text(scratchText), findsOneWidget);
      expect(session.openDocuments.documentsByPath, isEmpty);
      expect(
        (await session.listDirectory()).map((entry) => entry.path),
        isNot(contains('failed_save.dart')),
      );
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.byTooltip('Save as'), findsOneWidget);
    },
  );

  testWidgets(
    'does not overwrite an existing file when saving the scratch document',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'save-as-duplicate-name-ui-test',
      );

      const scratchText = 'void main() { print("keep scratch"); }';
      await tester.enterText(find.byType(TextField).first, scratchText);
      await tester.pump();

      await tester.tap(find.byTooltip('Save as'));
      await tester.pumpAndSettle();
      await tester.tap(explorerText('Workspace root'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this folder'));
      await tester.pumpAndSettle();

      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Name',
      );
      await tester.enterText(nameField, 'README.md');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(await session.workspace.readFile('README.md'), '# Workspace');
      expect(session.openDocuments.isOpen('README.md'), isFalse);
      expect(session.openDocuments.isOpen('scratch.dart'), isFalse);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text(scratchText), findsOneWidget);
    },
  );

  testWidgets('deletes a selected file after confirmation', (tester) async {
    final session = await _pumpGeneralWorkspaceEditor(
      tester, 'delete-file-ui-test',
    );

    await tester.longPress(explorerText('README.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    expect(find.text('Delete this item?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    final entries = await session.listDirectory();
    expect(entries.any((entry) => entry.path == 'README.md'), isFalse);
    expect(find.text('README.md'), findsNothing);
  });

  testWidgets('deletes a folder and its contents after confirmation',
      (tester) async {
    final session = await _pumpGeneralWorkspaceEditor(
      tester, 'delete-folder-ui-test',
    );

    await tester.longPress(explorerText('lib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    expect(find.text('Delete this item?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    final entries = await session.listDirectory();
    expect(entries.any((entry) => entry.path == 'lib'), isFalse);
    expect(find.text('lib'), findsNothing);
  });

  testWidgets(
    'deletes a file through the long-press menu',
    (tester) async {
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'long-press-delete-file-test',
      );

      await tester.longPress(explorerText('README.md'));
      await tester.pumpAndSettle();

      expect(find.text('Delete').last, findsOneWidget);
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(find.text('Delete this item?'), findsOneWidget);
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      final entries = await session.listDirectory();
      expect(entries.any((entry) => entry.path == 'README.md'), isFalse);
      expect(explorerText('README.md'), findsNothing);
    },
  );

  testWidgets(
    'deletes a folder and its contents through the long-press menu',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway();
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'long-press-delete-folder-test',
        gateway: gateway,
      );

      await tester.longPress(explorerText('lib'));
      await tester.pumpAndSettle();

      expect(find.text('Delete').last, findsOneWidget);
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(find.text('Delete this item?'), findsOneWidget);
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      final entries = await session.listDirectory();
      expect(entries.any((entry) => entry.path == 'lib'), isFalse);
      expect(gateway._nodes.containsKey('lib'), isFalse);
      expect(gateway._nodes.containsKey('lib/main.dart'), isFalse);
      expect(explorerText('lib'), findsNothing);
    },
  );

  testWidgets(
    'removes the exact matching Recent project after deleting its folder',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway();
      _EditorPageSessionController? controller;
      final session = await _pumpGeneralWorkspaceEditor(
        tester,
        'delete-remembered-folder-test',
        gateway: gateway,
        recentProjectUris: ['${_EditorPageWorkspaceGateway.rootUri}/lib'],
        onControllerCreated: (value) => controller = value,
      );

      expect(controller!.recentProjects.map((record) => record.uri),
          contains('${_EditorPageWorkspaceGateway.rootUri}/lib'));

      await tester.longPress(explorerText('lib'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(await session.listDirectory(), isNotEmpty);
      expect(controller!.recentProjects, isEmpty);
      expect(gateway._nodes.containsKey('lib'), isFalse);
    },
  );

  testWidgets(
    'keeps Recent projects unchanged after deleting an ordinary folder',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway();
      _EditorPageSessionController? controller;
      await _pumpGeneralWorkspaceEditor(
        tester,
        'delete-ordinary-folder-test',
        gateway: gateway,
        recentProjectUris: ['${_EditorPageWorkspaceGateway.rootUri}/lib'],
        onControllerCreated: (value) => controller = value,
      );

      await tester.longPress(explorerText('empty'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(
        controller!.recentProjects.map((record) => record.uri),
        ['${_EditorPageWorkspaceGateway.rootUri}/lib'],
      );
      expect(gateway._nodes.containsKey('empty'), isFalse);
    },
  );

  testWidgets(
    'keeps the Recent project when deleting its folder fails',
    (tester) async {
      final gateway = _EditorPageWorkspaceGateway()
        ..failDeleteUri = '${_EditorPageWorkspaceGateway.rootUri}/lib';
      _EditorPageSessionController? controller;
      await _pumpGeneralWorkspaceEditor(
        tester,
        'delete-remembered-folder-failure-test',
        gateway: gateway,
        recentProjectUris: ['${_EditorPageWorkspaceGateway.rootUri}/lib'],
        onControllerCreated: (value) => controller = value,
      );

      await tester.longPress(explorerText('lib'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(
        controller!.recentProjects.map((record) => record.uri),
        ['${_EditorPageWorkspaceGateway.rootUri}/lib'],
      );
      expect(gateway._nodes.containsKey('lib'), isTrue);
      expect(find.byType(SnackBar), findsOneWidget);
    },
  );

  testWidgets('cancelling Explorer deletion leaves the item unchanged',
      (tester) async {
    final session = await _pumpGeneralWorkspaceEditor(
      tester, 'cancel-delete-ui-test',
    );

    await tester.longPress(explorerText('README.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    expect(find.text('Delete this item?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    final entries = await session.listDirectory();
    expect(entries.any((entry) => entry.path == 'README.md'), isTrue);
    expect(find.text('README.md'), findsOneWidget);
  });

  testWidgets('does not delete a file that is open in the editor',
      (tester) async {
    final session = await _pumpGeneralWorkspaceEditor(
      tester, 'delete-open-file-ui-test',
    );

    await tester.tap(explorerText('README.md'));
    await tester.pumpAndSettle();
    expect(session.openDocuments.isOpen('README.md'), isTrue);

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this item?'), findsOneWidget);

    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    final entries = await session.listDirectory();
    expect(entries.any((entry) => entry.path == 'README.md'), isTrue);
    expect(session.openDocuments.isOpen('README.md'), isTrue);
    expect(explorerText('README.md'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

}



Future<WorkspaceEditorSession> _pumpGeneralWorkspaceEditor(
  WidgetTester tester,
  String id, {
  _EditorPageWorkspaceGateway? gateway,
  List<String> recentProjectUris = const [],
  void Function(_EditorPageSessionController)? onControllerCreated,
}) async {
  final workspaceGateway = gateway ?? _EditorPageWorkspaceGateway();
  final session = WorkspaceEditorSession(
    workspace: EditorWorkspace(
      id: id,
      rootPath: _EditorPageWorkspaceGateway.rootUri,
      fileSystem: SafWorkspaceFileSystem(
        rootUri: _EditorPageWorkspaceGateway.rootUri,
        gateway: workspaceGateway,
      ),
    ),
    fileOperations: SafEditorFileOperations(
      SafFileManagerService(
        rootUri: _EditorPageWorkspaceGateway.rootUri,
        gateway: workspaceGateway,
      ),
    ),
  );
  final preferences = _EditorPageMemoryPreferences(
    recentProjectUris: recentProjectUris,
  );
  final controller = _EditorPageSessionController(
    session,
    gateway: workspaceGateway,
    preferences: preferences,
  );
  onControllerCreated?.call(controller);
  await controller.initialize();

  addTearDown(() => session.close(discardChanges: true));
  addTearDown(controller.dispose);

  await tester.pumpWidget(
    MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: EditorPage(workspaceController: controller),
    ),
  );

  await tester.tap(find.byTooltip('Open Folder'));
  await tester.pumpAndSettle();

  return session;
}

class _EditorPageSessionController extends SafProjectController {
  _EditorPageSessionController(
    this.session, {
    _EditorPageWorkspaceGateway? gateway,
    _EditorPageMemoryPreferences? preferences,
  }) : super(
          repository: SafProjectRepository(
            gateway: gateway ?? _EditorPageWorkspaceGateway(),
            preferences: preferences ?? _EditorPageMemoryPreferences(),
          ),
        );

  final WorkspaceEditorSession session;

  @override
  Future<WorkspaceEditorSession?> pickGeneralWorkspace() async => session;
}

class _EditorPageMemoryPreferences implements SafProjectPreferences {
  _EditorPageMemoryPreferences({
    List<String> recentProjectUris = const [],
  }) {
    if (recentProjectUris.isNotEmpty) {
      _values['mobide.recent_projects'] = jsonEncode(
        recentProjectUris
            .map(
              (uri) => {
                'name': uri.split('/').last,
                'uri': uri,
                'lastOpenedAt': DateTime(2026).millisecondsSinceEpoch,
              },
            )
            .toList(),
      );
    }
  }

  final Map<String, String> _values = {};

  @override
  Future<String?> getString(String key) async => _values[key];

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> removeString(String key) async {
    _values.remove(key);
  }
}

class _EditorPageWorkspaceGateway
    implements
        SafWorkspaceGateway,
        SafFileManagerGateway,
        SafWorkspaceCopyWithNameGateway {
  static const rootUri = 'content://mobide/workspace';

  final Map<String, _EditorPageNode> _nodes = {
    '': _EditorPageNode.directory(),
    'lib': _EditorPageNode.directory(),
    'lib/main.dart': _EditorPageNode.file('void main() {}'),
    'empty': _EditorPageNode.directory(),
    'README.md': _EditorPageNode.file('# Workspace'),
  };

  final List<String> listedDirectories = [];
  String? failCopyAtPath;
  String? failDeleteUri;
  Object? createTextError;
  Completer<void>? createTextStarted;
  Completer<void>? createTextGate;

  String _pathForUri(String uri) {
    if (uri == rootUri) return '';
    final prefix = '$rootUri/';
    if (!uri.startsWith(prefix)) {
      throw StateError('Unknown workspace URI: $uri');
    }
    return uri.substring(prefix.length);
  }

  String _uriForPath(String path) =>
      path.isEmpty ? rootUri : '$rootUri/$path';

  String _join(String parent, String name) =>
      parent.isEmpty ? name : '$parent/$name';

  String _parentOf(String path) {
    final index = path.lastIndexOf('/');
    return index < 0 ? '' : path.substring(0, index);
  }

  SafWorkspaceEntry _entry(String path) {
    final node = _nodes[path];
    if (node == null) throw StateError('Missing node: $path');
    final name = path.isEmpty ? 'workspace' : path.split('/').last;
    return SafWorkspaceEntry(
      uri: _uriForPath(path),
      name: name,
      isDirectory: node.isDirectory,
      relativePath: path,
      length: node.content.length,
      mimeType: node.isDirectory ? null : 'text/plain',
    );
  }

  @override
  Future<SafWorkspaceEntry?> pickDirectory() async => _entry('');

  @override
  Future<bool> hasPersistedAccess(String uri) async {
    try {
      return _nodes[_pathForUri(uri)]?.isDirectory ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Stream<SafWorkspaceEntry> walk(String rootUri) async* {
    for (final path in _nodes.keys) {
      if (path.isNotEmpty && !_nodes[path]!.isDirectory) {
        yield _entry(path);
      }
    }
  }

  @override
  Future<SafWorkspaceEntry?> child(
    String rootUri,
    List<String> pathSegments,
  ) async {
    final path = pathSegments.join('/');
    return _nodes.containsKey(path) ? _entry(path) : null;
  }

  @override
  Future<String> ensureDirectory(
    String rootUri,
    List<String> pathSegments,
  ) async {
    var path = '';
    for (final segment in pathSegments) {
      path = _join(path, segment);
      _nodes.putIfAbsent(path, _EditorPageNode.directory);
    }
    return _uriForPath(path);
  }

  @override
  Future<String> readText(String fileUri) async {
    final path = _pathForUri(fileUri);
    final node = _nodes[path];
    if (node == null || node.isDirectory) {
      throw StateError('Not a file: $path');
    }
    return node.content;
  }

  @override
  Future<void> writeText(
    String directoryUri,
    String fileName,
    String content,
  ) async {
    final path = _join(_pathForUri(directoryUri), fileName);
    final node = _nodes[path];
    if (node == null || node.isDirectory) {
      throw StateError('File does not exist: $path');
    }
    node.content = content;
  }

  @override
  Future<SafWorkspaceEntry> createText(
    String directoryUri,
    String fileName,
    String content,
  ) async {
    final path = _join(_pathForUri(directoryUri), fileName);
    final started = createTextStarted;
    if (started != null && !started.isCompleted) {
      started.complete();
    }
    final gate = createTextGate;
    if (gate != null) await gate.future;
    final error = createTextError;
    if (error != null) throw error;
    if (_nodes.containsKey(path)) throw StateError('Already exists: $path');
    _nodes[path] = _EditorPageNode.file(content);
    return _entry(path);
  }

  @override
  Future<void> delete(String uri) async {
    if (uri == failDeleteUri) {
      throw StateError('Simulated delete failure for $uri');
    }
    final path = _pathForUri(uri);
    _nodes.removeWhere((key, _) => key == path || key.startsWith('$path/'));
  }

  @override
  Future<List<SafWorkspaceEntry>> listChildren(String directoryUri) async {
    final directory = _pathForUri(directoryUri);
    listedDirectories.add(directory);
    return _nodes.keys
        .where((path) => path.isNotEmpty && _parentOf(path) == directory)
        .map(_entry)
        .toList(growable: false);
  }

  @override
  Future<SafWorkspaceEntry?> stat(String uri) async {
    final path = _pathForUri(uri);
    return _nodes.containsKey(path) ? _entry(path) : null;
  }

  @override
  Future<SafWorkspaceEntry> createDirectory(
    String parentUri,
    String name,
  ) async {
    final path = _join(_pathForUri(parentUri), name);
    if (_nodes.containsKey(path)) throw StateError('Already exists: $path');
    _nodes[path] = _EditorPageNode.directory();
    return _entry(path);
  }

  @override
  Future<SafWorkspaceEntry> createFile(
    String parentUri,
    String name,
    String content,
  ) =>
      createText(parentUri, name, content);

  @override
  Future<SafWorkspaceEntry> createFileBytes(
    String parentUri,
    String name,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) =>
      createText(parentUri, name, String.fromCharCodes(bytes));

  @override
  Future<SafWorkspaceEntry> rename(String uri, String newName) async {
    final oldPath = _pathForUri(uri);
    final newPath = _join(_parentOf(oldPath), newName);
    final node = _nodes[oldPath];
    if (node == null || _nodes.containsKey(newPath)) {
      throw StateError('Cannot rename $oldPath');
    }

    final subtree = _nodes.entries
        .where(
          (entry) =>
              entry.key == oldPath || entry.key.startsWith('$oldPath/'),
        )
        .toList(growable: false);
    for (final entry in subtree) {
      _nodes.remove(entry.key);
    }
    for (final entry in subtree) {
      final mappedPath = entry.key == oldPath
          ? newPath
          : '$newPath${entry.key.substring(oldPath.length)}';
      _nodes[mappedPath] = entry.value;
    }

    return _entry(newPath);
  }

  @override
  Future<SafWorkspaceEntry> copy(
    String uri,
    String destinationDirectoryUri,
  ) {
    final sourcePath = _pathForUri(uri);
    return copyAs(
      uri,
      destinationDirectoryUri,
      sourcePath.split('/').last,
    );
  }

  @override
  Future<SafWorkspaceEntry> copyAs(
    String uri,
    String destinationDirectoryUri,
    String destinationName,
  ) async {
    final sourcePath = _pathForUri(uri);
    if (sourcePath == failCopyAtPath) {
      throw StateError('Simulated copy failure for $sourcePath');
    }

    final destination = _join(
      _pathForUri(destinationDirectoryUri),
      destinationName,
    );
    final source = _nodes[sourcePath];
    if (source == null || _nodes.containsKey(destination)) {
      throw StateError('Cannot copy $sourcePath as $destinationName');
    }

    final subtree = _nodes.entries
        .where(
          (entry) =>
              entry.key == sourcePath ||
              entry.key.startsWith('$sourcePath/'),
        )
        .toList(growable: false);

    for (final entry in subtree) {
      final mappedPath = entry.key == sourcePath
          ? destination
          : '$destination${entry.key.substring(sourcePath.length)}';
      _nodes[mappedPath] = _EditorPageNode(
        isDirectory: entry.value.isDirectory,
        content: entry.value.content,
      );
    }

    return _entry(destination);
  }

  @override
  Future<SafWorkspaceEntry> move(
    String uri,
    String destinationDirectoryUri,
  ) async {
    final copied = await copy(uri, destinationDirectoryUri);
    await delete(uri);
    return copied;
  }
}

class _EditorPageNode {
  _EditorPageNode({
    required this.isDirectory,
    this.content = '',
  });

  factory _EditorPageNode.directory() =>
      _EditorPageNode(isDirectory: true);

  factory _EditorPageNode.file(String content) =>
      _EditorPageNode(isDirectory: false, content: content);

  final bool isDirectory;
  String content;
}
