import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/editor/widgets/code_editor_surface.dart';

void main() {
  testWidgets('renders line numbers for LF, CRLF and CR endings',
      (tester) async {
    final controller = TextEditingController(text: 'one\ntwo\r\nthree\rfour');
    final focusNode = FocusNode();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CodeEditorSurface(
            controller: controller,
            focusNode: focusNode,
            autofocus: false,
          ),
        ),
      ),
    );

    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    focusNode.dispose();
  });

  testWidgets('updates line numbers when the document changes',
      (tester) async {
    final controller = TextEditingController(text: 'first');
    final focusNode = FocusNode();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CodeEditorSurface(
            controller: controller,
            focusNode: focusNode,
            autofocus: false,
          ),
        ),
      ),
    );

    expect(find.text('2'), findsNothing);

    controller.text = 'first\nsecond\nthird';
    await tester.pump();

    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    focusNode.dispose();
  });

  testWidgets('keeps line numbers aligned with text rows including blank lines',
      (tester) async {
    final lines = List<String>.generate(
      40,
      (index) => index % 4 == 1 ? '' : 'line${index + 1}',
    );
    final lineStarts = <int>[];
    var textOffset = 0;

    for (final line in lines) {
      lineStarts.add(textOffset);
      textOffset += line.length + 1;
    }

    final controller = TextEditingController(text: lines.join('\n'));
    final focusNode = FocusNode();

    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CodeEditorSurface(
            controller: controller,
            focusNode: focusNode,
            autofocus: false,
          ),
        ),
      ),
    );

    final editableState = tester.state<EditableTextState>(
      find.byType(EditableText),
    );
    final editable = editableState.renderEditable;

    void expectLinesAligned(List<int> indexes) {
      final firstIndex = indexes.first;
      final firstNumberRect = tester.getRect(
        find.byKey(ValueKey('line-number-row-$firstIndex')),
      );
      final firstCaretRect = editable.getLocalRectForCaret(
        TextPosition(offset: lineStarts[firstIndex]),
      );
      final firstCaretCenter = editable.localToGlobal(
        firstCaretRect.center,
      );

      for (final index in indexes.skip(1)) {
        final numberRect = tester.getRect(
          find.byKey(ValueKey('line-number-row-$index')),
        );
        final caretRect = editable.getLocalRectForCaret(
          TextPosition(offset: lineStarts[index]),
        );
        final caretCenter = editable.localToGlobal(caretRect.center);

        final gutterDelta =
            numberRect.center.dy - firstNumberRect.center.dy;
        final editorDelta =
            caretCenter.dy - firstCaretCenter.dy;

        expect(
          gutterDelta,
          closeTo(editorDelta, 1),
          reason: 'Line ${index + 1} spacing should match its text row.',
        );
      }
    }

    expectLinesAligned([0, 1, 2, 3]);

    final initialScrollOffset = editable.offset.pixels;

    await tester.drag(
      find.byType(TextField),
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();

    expect(editable.offset.pixels, greaterThan(initialScrollOffset));
    expectLinesAligned([8, 9, 10, 11]);
  });

  testWidgets('switches its text listener when the controller changes',
      (tester) async {
    final firstController = TextEditingController(text: 'first');
    final secondController = TextEditingController(text: 'one\ntwo');
    final focusNode = FocusNode();

    Widget buildSurface(TextEditingController controller) {
      return MaterialApp(
        home: Scaffold(
          body: CodeEditorSurface(
            controller: controller,
            focusNode: focusNode,
            autofocus: false,
          ),
        ),
      );
    }

    await tester.pumpWidget(buildSurface(firstController));
    expect(find.text('2'), findsNothing);

    await tester.pumpWidget(buildSurface(secondController));
    expect(find.text('2'), findsOneWidget);

    firstController.text = 'first\nsecond\nthird';
    await tester.pump();

    expect(find.text('3'), findsNothing);

    secondController.text = 'one\ntwo\nthree';
    await tester.pump();

    expect(find.text('3'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    firstController.dispose();
    secondController.dispose();
    focusNode.dispose();
  });

  testWidgets('keeps the gutter and editor scroll positions synchronized',
      (tester) async {
    final controller = TextEditingController(
      text: List.generate(100, (index) => 'line $index').join('\n'),
    );
    final focusNode = FocusNode();

    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CodeEditorSurface(
            controller: controller,
            focusNode: focusNode,
            autofocus: false,
          ),
        ),
      ),
    );

    await tester.drag(find.byType(TextField), const Offset(0, -350));
    await tester.pumpAndSettle();

    final scrollables = tester.stateList<ScrollableState>(
      find.descendant(
        of: find.byType(CodeEditorSurface),
        matching: find.byType(Scrollable),
      ),
    ).toList(growable: false);

    expect(scrollables, hasLength(2));
    expect(
      scrollables[0].position.pixels,
      closeTo(scrollables[1].position.pixels, 1),
    );

    // Scrolling the gutter must also move the editor.
    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();

    expect(
      scrollables[0].position.pixels,
      closeTo(scrollables[1].position.pixels, 1),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    controller.dispose();
    focusNode.dispose();
  });

  testWidgets('expands gutter width for line numbers with more digits',
      (tester) async {
    final controller = TextEditingController(
      text: List<String>.filled(10000, 'line').join('\n'),
    );
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CodeEditorSurface(
            controller: controller,
            focusNode: focusNode,
            autofocus: false,
          ),
        ),
      ),
    );

    final gutter = find.byKey(const ValueKey('line-number-gutter'));
    expect(gutter, findsOneWidget);
    expect(tester.getSize(gutter).width, greaterThan(48));
  });



  testWidgets('updates gutter width when line count gains a digit',
      (tester) async {
    final controller = TextEditingController(
      text: List<String>.filled(9, 'line').join('\n'),
    );
    final focusNode = FocusNode();

    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CodeEditorSurface(
            controller: controller,
            focusNode: focusNode,
            autofocus: false,
          ),
        ),
      ),
    );

    final gutter = find.byKey(
      const ValueKey('line-number-gutter'),
    );
    final initialWidth = tester.getSize(gutter).width;

    controller.text = List<String>.filled(10, 'line').join('\n');
    await tester.pump();

    expect(tester.getSize(gutter).width, greaterThan(initialWidth));
  });

}
