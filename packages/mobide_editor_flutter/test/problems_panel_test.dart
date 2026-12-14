import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide_editor_flutter/mobide_editor_flutter.dart';

void main() {
  const source = 'void main() {\n  final value = 1;\n  print(value)\n}';

  const error = EditorDiagnostic(
    code: 'MISSING_SEMICOLON',
    message: 'Expected a semicolon.',
    severity: DiagnosticSeverity.error,
    startOffset: 42,
    length: 5,
    filePath: 'main.dart',
  );

  const warning = EditorDiagnostic(
    code: 'UNUSED_LOCAL_VARIABLE',
    message: 'Unused local variable.',
    severity: DiagnosticSeverity.warning,
    startOffset: 20,
    length: 5,
    filePath: 'main.dart',
  );

  Future<void> pumpPanel(
    WidgetTester tester, {
    required List<EditorDiagnostic> diagnostics,
    required ValueChanged<EditorDiagnostic> onSelected,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 480,
            child: ProblemsPanel(
              diagnostics: diagnostics,
              source: source,
              onDiagnosticSelected: onSelected,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows severity counts and diagnostic messages',
      (tester) async {
    await pumpPanel(
      tester,
      diagnostics: const [error, warning],
      onSelected: (_) {},
    );

    expect(find.text('PROBLEMS'), findsOneWidget);
    expect(find.text('Expected a semicolon.'), findsOneWidget);
    expect(find.text('Unused local variable.'), findsOneWidget);
    expect(find.text('Errors 1'), findsOneWidget);
    expect(find.text('Warnings 1'), findsOneWidget);
  });

  testWidgets('filters diagnostics by severity', (tester) async {
    await pumpPanel(
      tester,
      diagnostics: const [error, warning],
      onSelected: (_) {},
    );

    await tester.tap(find.text('Errors 1'));
    await tester.pumpAndSettle();

    expect(find.text('Expected a semicolon.'), findsOneWidget);
    expect(find.text('Unused local variable.'), findsNothing);
  });

  testWidgets('shows an empty state when there are no diagnostics',
      (tester) async {
    await pumpPanel(
      tester,
      diagnostics: const [],
      onSelected: (_) {},
    );

    expect(find.text('No problems detected'), findsOneWidget);
  });

  testWidgets('reports the selected diagnostic', (tester) async {
    EditorDiagnostic? selected;

    await pumpPanel(
      tester,
      diagnostics: const [error, warning],
      onSelected: (diagnostic) => selected = diagnostic,
    );

    await tester.tap(find.text('Expected a semicolon.'));
    expect(selected, error);
  });
}
