import 'package:material_ui/material_ui.dart' hide GlobalMaterialLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/l10n/generated/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:mobide/features/editor/widgets/project_file_browser.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

void main() {
  testWidgets('shows an empty state when the project has no files',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            files: const [],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('No files in this project'), findsOneWidget);
  });

  testWidgets('shows nested paths and marks the active dirty file',
      (tester) async {
    final files = [
      WorkspaceFile(path: 'lib/main.dart'),
      WorkspaceFile(path: 'index.html'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            files: files,
            activePath: 'lib/main.dart',
            dirtyPaths: {'lib/main.dart'},
            onFileSelected: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('lib'), findsOneWidget);
    expect(find.text('main.dart'), findsOneWidget);
    expect(find.text('index.html'), findsOneWidget);
    expect(find.byTooltip('Unsaved changes'), findsOneWidget);
  });

  testWidgets('expands and collapses folders', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            files: [
              WorkspaceFile(path: 'lib/main.dart'),
              WorkspaceFile(path: 'lib/utils/helper.dart'),
              WorkspaceFile(path: 'test/widget_test.dart'),
            ],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('main.dart'), findsOneWidget);
    expect(find.text('utils'), findsOneWidget);
    expect(find.text('helper.dart'), findsOneWidget);

    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();

    expect(find.text('main.dart'), findsNothing);
    expect(find.text('utils'), findsNothing);
    expect(find.text('helper.dart'), findsNothing);
    expect(find.text('test'), findsOneWidget);

    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();

    expect(find.text('main.dart'), findsOneWidget);
    expect(find.text('utils'), findsOneWidget);
    expect(find.text('helper.dart'), findsOneWidget);
  });

  testWidgets('preserves folder state when the file list updates',
      (tester) async {
    final key = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            key: key,
            files: [
              WorkspaceFile(path: 'lib/main.dart'),
            ],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (_) {},
          ),
        ),
      ),
    );

    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();
    expect(find.text('main.dart'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            key: key,
            files: [
              WorkspaceFile(path: 'lib/main.dart'),
              WorkspaceFile(path: 'lib/new_file.dart'),
              WorkspaceFile(path: 'new_feature/feature.dart'),
            ],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('main.dart'), findsNothing);
    expect(find.text('new_file.dart'), findsNothing);
    expect(find.text('new_feature'), findsOneWidget);
    expect(find.text('feature.dart'), findsOneWidget);
  });

  testWidgets('calls the selection callback with the tapped file path',
      (tester) async {
    String? selectedPath;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            files: [WorkspaceFile(path: 'lib/main.dart')],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (path) => selectedPath = path,
          ),
        ),
      ),
    );

    await tester.tap(find.text('main.dart'));
    expect(selectedPath, 'lib/main.dart');
  });

  testWidgets('keeps unsupported files visible but disables selection',
      (tester) async {
    String? selectedPath;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            files: [
              WorkspaceFile(path: 'assets/logo.png'),
              WorkspaceFile(path: 'docs/manual.pdf'),
              WorkspaceFile(path: 'lib/main.dart'),
            ],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (path) => selectedPath = path,
          ),
        ),
      ),
    );

    expect(find.text('logo.png'), findsOneWidget);
    expect(find.text('manual.pdf'), findsOneWidget);
    expect(find.text('main.dart'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsNWidgets(2));

    await tester.tap(find.text('logo.png'));
    await tester.pump();

    expect(selectedPath, isNull);

    await tester.tap(find.text('main.dart'));
    expect(selectedPath, 'lib/main.dart');
  });


  testWidgets('localizes the Explorer empty state in Persian', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fa'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(
          body: ProjectFileBrowser(
            files: const [],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('در این پروژه فایلی وجود ندارد'), findsOneWidget);
  });

  testWidgets('localizes unsupported file tooltip in Persian', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fa'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(
          body: ProjectFileBrowser(
            files: [WorkspaceFile(path: 'assets/logo.png')],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (_) {},
          ),
        ),
      ),
    );

    expect(
      find.byTooltip('این نوع فایل پشتیبانی نمی‌شود'),
      findsOneWidget,
    );
  });

}
