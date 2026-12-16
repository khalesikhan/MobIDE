import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/editor/widgets/code_editor_surface.dart';

void main() {
  testWidgets('renders line numbers for LF, CRLF and CR endings',
      (tester) async {
    final controller = TextEditingController(text: 'one\ntwo\r\nthree\rfour');
    final focusNode = FocusNode();

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => Material(child: child!),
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
        builder: (context, child) => Material(child: child!),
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

  testWidgets('switches its text listener when the controller changes',
      (tester) async {
    final firstController = TextEditingController(text: 'first');
    final secondController = TextEditingController(text: 'one\ntwo');
    final focusNode = FocusNode();

    Widget buildSurface(TextEditingController controller) {
      return MaterialApp(
        builder: (context, child) => Material(child: child!),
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
        builder: (context, child) => Material(child: child!),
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
}
