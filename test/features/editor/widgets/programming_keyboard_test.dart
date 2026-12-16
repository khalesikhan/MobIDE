import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/editor/widgets/programming_keyboard.dart';

void main() {
  testWidgets('inserts four spaces when Tab is tapped', (tester) async {
    String? inserted;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProgrammingKeyboard(onInsert: (value) => inserted = value),
        ),
      ),
    );

    await tester.tap(find.text('Tab'));
    expect(inserted, '    ');
  });

  testWidgets('inserts paired delimiters and symbols', (tester) async {
    final inserted = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProgrammingKeyboard(onInsert: inserted.add),
        ),
      ),
    );

    for (final key in ['()', '{}', '[]', '=>', '=', ';', ':', '.', "'", '"']) {
      await tester.tap(find.text(key));
      await tester.pump();
    }

    expect(
      inserted,
      ['()', '{}', '[]', '=>', '=', ';', ':', '.', "'", '"'],
    );
  });
}
