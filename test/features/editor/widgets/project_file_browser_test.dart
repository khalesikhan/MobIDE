import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/l10n/generated/app_localizations.dart';
import 'package:mobide/features/editor/widgets/project_file_browser.dart';
import 'package:mobide/features/editor/application/editor_file_operations.dart';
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

  testWidgets(
    'keeps Explorer icons on the physical left while Persian names stay RTL',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fa'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Directionality(
            textDirection: TextDirection.ltr,
            child: Scaffold(
              body: ProjectFileBrowser(
                files: [WorkspaceFile(path: 'پروژه/main.dart')],
                activePath: null,
                dirtyPaths: const {},
                onFileSelected: (_) {},
              ),
            ),
          ),
        ),
      );

      final name = tester.widget<Text>(find.text('پروژه'));
      expect(name.textDirection, TextDirection.rtl);
      final iconX = tester.getCenter(find.byIcon(Icons.folder_rounded)).dx;
      final nameX = tester.getCenter(find.text('پروژه')).dx;
      expect(iconX, lessThan(nameX));
    },
  );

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



  testWidgets('lazy loads directories and displays empty folders',
      (tester) async {
    final requestedPaths = <String>[];

    Future<List<EditorFileEntry>> loadDirectory(String path) async {
      requestedPaths.add(path);
      if (path.isEmpty) {
        return const [
          EditorFileEntry(path: 'lib', name: 'lib', isDirectory: true),
          EditorFileEntry(
            path: 'empty',
            name: 'empty',
            isDirectory: true,
          ),
        ];
      }
      if (path == 'lib') {
        return const [
          EditorFileEntry(
            path: 'lib/main.dart',
            name: 'main.dart',
            isDirectory: false,
          ),
        ];
      }
      return const [];
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            files: const [],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (_) {},
            loadDirectory: loadDirectory,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(requestedPaths, ['']);
    expect(find.text('lib'), findsOneWidget);
    expect(find.text('empty'), findsOneWidget);
    expect(find.text('main.dart'), findsNothing);

    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();

    expect(requestedPaths, ['', 'lib']);
    expect(find.text('main.dart'), findsOneWidget);
    expect(find.text('empty'), findsOneWidget);
  });

  testWidgets('retries a directory after its first load fails',
      (tester) async {
    var directoryAttempts = 0;

    Future<List<EditorFileEntry>> loadDirectory(String path) async {
      if (path.isEmpty) {
        return const [
          EditorFileEntry(path: 'lib', name: 'lib', isDirectory: true),
        ];
      }

      directoryAttempts++;
      if (directoryAttempts == 1) {
        throw Exception('Temporary read failure');
      }

      return const [
        EditorFileEntry(
          path: 'lib/main.dart',
          name: 'main.dart',
          isDirectory: false,
        ),
      ];
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            files: const [],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (_) {},
            loadDirectory: loadDirectory,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Temporary read failure'), findsOneWidget);
    expect(find.text('main.dart'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(directoryAttempts, 2);
    expect(find.text('main.dart'), findsOneWidget);
  });

  testWidgets('preserves expanded folders after refresh',
      (tester) async {
    final requestedPaths = <String>[];

    Future<List<EditorFileEntry>> loadDirectory(String path) async {
      requestedPaths.add(path);

      if (path.isEmpty) {
        return const [
          EditorFileEntry(
            path: 'lib',
            name: 'lib',
            isDirectory: true,
          ),
        ];
      }

      if (path == 'lib') {
        return const [
          EditorFileEntry(
            path: 'lib/src',
            name: 'src',
            isDirectory: true,
          ),
        ];
      }

      if (path == 'lib/src') {
        return const [
          EditorFileEntry(
            path: 'lib/src/main.dart',
            name: 'main.dart',
            isDirectory: false,
          ),
        ];
      }

      return const [];
    }

    Widget buildBrowser(int refreshToken) {
      return MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            files: const [],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (_) {},
            loadDirectory: loadDirectory,
            refreshToken: refreshToken,
          ),
        ),
      );
    }

    await tester.pumpWidget(buildBrowser(0));
    await tester.pumpAndSettle();

    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('src'));
    await tester.pumpAndSettle();

    expect(find.text('main.dart'), findsOneWidget);
    expect(requestedPaths, ['', 'lib', 'lib/src']);

    await tester.pumpWidget(buildBrowser(1));
    await tester.pumpAndSettle();

    expect(
      requestedPaths,
      ['', 'lib', 'lib/src', '', 'lib', 'lib/src'],
    );
    expect(find.text('lib'), findsOneWidget);
    expect(find.text('src'), findsOneWidget);
    expect(find.text('main.dart'), findsOneWidget);
  });

  testWidgets('reloads the root when the refresh token changes',
      (tester) async {
    var rootLoads = 0;

    Future<List<EditorFileEntry>> loadDirectory(String path) async {
      if (path.isEmpty) {
        rootLoads++;
        return [
          EditorFileEntry(
            path: 'file_$rootLoads.dart',
            name: 'file_$rootLoads.dart',
            isDirectory: false,
          ),
        ];
      }
      return const [];
    }

    Widget buildBrowser(int refreshToken) {
      return MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            files: const [],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (_) {},
            loadDirectory: loadDirectory,
            refreshToken: refreshToken,
          ),
        ),
      );
    }

    await tester.pumpWidget(buildBrowser(0));
    await tester.pumpAndSettle();

    expect(rootLoads, 1);
    expect(find.text('file_1.dart'), findsOneWidget);

    await tester.pumpWidget(buildBrowser(1));
    await tester.pumpAndSettle();

    expect(rootLoads, 2);
    expect(find.text('file_1.dart'), findsNothing);
    expect(find.text('file_2.dart'), findsOneWidget);
  });


  testWidgets('selects tree nodes and handles long press without opening files',
      (tester) async {
    final selectedPaths = <String>[];
    final longPressedPaths = <String>[];
    final openedPaths = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            files: [
              WorkspaceFile(path: 'lib/main.dart'),
              WorkspaceFile(path: 'assets/logo.png'),
            ],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: openedPaths.add,
            onNodeSelected: (path, _) => selectedPaths.add(path),
            onNodeLongPress: (path, _) => longPressedPaths.add(path),
          ),
        ),
      ),
    );

    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();
    expect(selectedPaths, ['lib']);
    expect(openedPaths, isEmpty);

    final mainFileWasVisibleBeforeLongPress =
        find.text('main.dart').evaluate().isNotEmpty;

    await tester.longPress(find.text('lib'));
    await tester.pumpAndSettle();

    expect(longPressedPaths, ['lib']);
    expect(openedPaths, isEmpty);
    expect(
      find.text('main.dart').evaluate().isNotEmpty,
      mainFileWasVisibleBeforeLongPress,
    );
    final libRow = find.ancestor(
      of: find.text('lib'),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(
        of: libRow,
        matching: find.byIcon(Icons.keyboard_arrow_right_rounded),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: libRow,
        matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
      ),
      findsNothing,
    );

    await tester.tap(find.text('assets'));
    await tester.pumpAndSettle();
    expect(selectedPaths.last, 'assets');

    final assetsRow = find.ancestor(
      of: find.text('assets'),
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(
        of: assetsRow,
        matching: find.byIcon(Icons.keyboard_arrow_right_rounded),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('logo.png'));
    await tester.pump();
    expect(selectedPaths.last, 'assets/logo.png');
    expect(openedPaths, isEmpty);

    await tester.longPress(find.text('logo.png'));
    await tester.pump();
    expect(selectedPaths.last, 'assets/logo.png');
    expect(longPressedPaths, ['lib', 'assets/logo.png']);
    expect(openedPaths, isEmpty);
    expect(find.text('logo.png'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_right_rounded));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('main.dart'));
    await tester.pump();
    expect(selectedPaths.last, 'lib/main.dart');
    expect(longPressedPaths, ['lib', 'assets/logo.png', 'lib/main.dart']);
    expect(openedPaths, isEmpty);
  });


  testWidgets('folder arrow toggles expansion independently of the row',
      (tester) async {
    final selectedPaths = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectFileBrowser(
            files: [
              WorkspaceFile(path: 'lib/main.dart'),
            ],
            activePath: null,
            dirtyPaths: const {},
            onFileSelected: (_) {},
            onNodeSelected: (path, _) => selectedPaths.add(path),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('main.dart'), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await tester.pumpAndSettle();

    expect(selectedPaths, ['lib']);
    expect(find.text('main.dart'), findsNothing);
    expect(find.byIcon(Icons.keyboard_arrow_right_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_right_rounded));
    await tester.pumpAndSettle();

    expect(find.text('main.dart'), findsOneWidget);

    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();

    expect(find.text('main.dart'), findsNothing);
  });


  testWidgets(
    'destination mode allows selecting an empty workspace root',
    (tester) async {
      final selectedDestinations = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProjectFileBrowser(
              files: const [],
              activePath: null,
              dirtyPaths: const {},
              onFileSelected: (_) {},
              loadDirectory: (_) async => const [],
              destinationSelection: true,
              onDestinationSelected: selectedDestinations.add,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Workspace root'), findsOneWidget);
      await tester.tap(find.text('Workspace root'));
      await tester.pumpAndSettle();

      expect(selectedDestinations, ['']);
    },
  );

  testWidgets(
    'destination mode selects folders without toggling or opening files',
    (tester) async {
      String? selectedDestination;
      final openedPaths = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProjectFileBrowser(
              files: [
                WorkspaceFile(path: 'lib/main.dart'),
                WorkspaceFile(path: 'README.md'),
              ],
              activePath: null,
              dirtyPaths: const {},
              onFileSelected: openedPaths.add,
              destinationSelection: true,
              destinationPath: null,
              onDestinationSelected: (path) {
                selectedDestination = path;
              },
            ),
          ),
        ),
      );

      expect(find.text('main.dart'), findsOneWidget);

      await tester.tap(find.text('lib'));
      await tester.pumpAndSettle();

      expect(selectedDestination, 'lib');
      expect(find.text('main.dart'), findsOneWidget);
      expect(openedPaths, isEmpty);

      await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
      await tester.pumpAndSettle();
      expect(find.text('main.dart'), findsNothing);

      await tester.tap(find.byIcon(Icons.keyboard_arrow_right_rounded));
      await tester.pumpAndSettle();
      expect(find.text('main.dart'), findsOneWidget);

      await tester.tap(find.text('main.dart'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('main.dart'));
      await tester.pumpAndSettle();

      expect(selectedDestination, 'lib');
      expect(openedPaths, isEmpty);
    },
  );


  testWidgets(
    'destination mode works with lazy-loaded directories',
    (tester) async {
      final requestedPaths = <String>[];
      final openedPaths = <String>[];
      final selectedDestinations = <String>[];

      Future<List<EditorFileEntry>> loadDirectory(String path) async {
        requestedPaths.add(path);
        if (path.isEmpty) {
          return const [
            EditorFileEntry(path: 'lib', name: 'lib', isDirectory: true),
          ];
        }
        if (path == 'lib') {
          return const [
            EditorFileEntry(
              path: 'lib/main.dart',
              name: 'main.dart',
              isDirectory: false,
            ),
          ];
        }
        return const [];
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProjectFileBrowser(
              files: const [],
              activePath: null,
              dirtyPaths: const {},
              onFileSelected: openedPaths.add,
              loadDirectory: loadDirectory,
              destinationSelection: true,
              onDestinationSelected: selectedDestinations.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(requestedPaths, ['']);
      expect(find.text('lib'), findsOneWidget);
      expect(find.text('main.dart'), findsNothing);

      await tester.tap(find.byIcon(Icons.keyboard_arrow_right_rounded));
      await tester.pumpAndSettle();

      expect(requestedPaths, ['', 'lib']);
      expect(find.text('main.dart'), findsOneWidget);

      await tester.tap(find.text('lib'));
      await tester.pumpAndSettle();

      expect(selectedDestinations, ['lib']);
      expect(find.text('main.dart'), findsOneWidget);

      await tester.tap(find.text('main.dart'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('main.dart'));
      await tester.pumpAndSettle();

      expect(selectedDestinations, ['lib']);
      expect(openedPaths, isEmpty);
    },
  );


  testWidgets('supports multi-selection without conflicting with folder expansion or long press',
      (tester) async {
    final selectedPaths = <String>{};
    final selectedNodePaths = <String>[];
    final longPressedPaths = <String>[];
    final openedPaths = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ProjectFileBrowser(
              files: [
                WorkspaceFile(path: 'lib/main.dart'),
                WorkspaceFile(path: 'README.md'),
              ],
              activePath: null,
              dirtyPaths: const {},
              onFileSelected: openedPaths.add,
              onNodeSelected: (path, _) => selectedNodePaths.add(path),
              multiSelectionMode: true,
              multiSelectedPaths: selectedPaths,
              onMultiSelectionToggle: (path) {
                setState(() {
                  if (!selectedPaths.add(path)) {
                    selectedPaths.remove(path);
                  }
                });
              },
              onNodeLongPress: (path, _) => longPressedPaths.add(path),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();
    expect(selectedPaths, {'lib'});
    // Legacy tree construction expands discovered folders initially.
    // Multi-selection must preserve that expansion state.
    expect(find.text('main.dart'), findsOneWidget);

    final libRow = find.ancestor(
      of: find.text('lib'),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(
        of: libRow,
        matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
      ),
      findsOneWidget,
    );
    expect(selectedNodePaths, isEmpty);

    await tester.tap(
      find.descendant(
        of: libRow,
        matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('main.dart'), findsNothing);
    expect(selectedPaths, {'lib'});
    expect(selectedNodePaths, isEmpty);

    await tester.tap(
      find.descendant(
        of: libRow,
        matching: find.byIcon(Icons.keyboard_arrow_right_rounded),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('main.dart'), findsOneWidget);
    expect(selectedPaths, {'lib'});
    expect(selectedNodePaths, isEmpty);

    await tester.tap(find.text('main.dart'));
    await tester.pumpAndSettle();
    expect(selectedPaths, {'lib', 'lib/main.dart'});

    await tester.tap(find.text('README.md'));
    await tester.pumpAndSettle();
    expect(selectedPaths, {'lib', 'lib/main.dart', 'README.md'});

    await tester.tap(find.text('README.md'));
    await tester.pumpAndSettle();
    expect(selectedPaths, {'lib', 'lib/main.dart'});

    await tester.longPress(find.text('main.dart'));
    await tester.pumpAndSettle();
    expect(longPressedPaths, isEmpty);
    expect(openedPaths, isEmpty);
  });

}