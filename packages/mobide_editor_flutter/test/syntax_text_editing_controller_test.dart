import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide_editor_flutter/mobide_editor_flutter.dart';

void main() {
  group('SyntaxTextEditingController', () {
    test('preserves initial text and selection from TextEditingValue', () {
      final controller = SyntaxTextEditingController.fromValue(
        const TextEditingValue(
          text: 'final value = 42;',
          selection: TextSelection.collapsed(offset: 7),
        ),
      );

      expect(controller.text, 'final value = 42;');
      expect(
        controller.selection,
        const TextSelection.collapsed(offset: 7),
      );

      controller.dispose();
    });

    testWidgets('creates styled spans for Dart tokens', (tester) async {
      final controller = SyntaxTextEditingController(
        text: "final answer = 'MobIDE';",
      );

      late TextSpan result;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) {
              result = controller.buildTextSpan(
                context: context,
                style: const TextStyle(fontSize: 14),
                withComposing: false,
              );
              return RichText(text: result);
            },
          ),
        ),
      );

      final children = result.children!.cast<TextSpan>();

      final keyword = children.firstWhere(
        (span) => span.text == 'final',
      );
      final string = children.firstWhere(
        (span) => span.text == "'MobIDE'",
      );

      expect(keyword.style?.color, const Color(0xFFC792EA));
      expect(string.style?.color, const Color(0xFFC3E88D));

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });

    testWidgets('preserves the complete source in generated spans',
        (tester) async {
      const source = "void main() {\n  print('hello');\n}";
      final controller = SyntaxTextEditingController(text: source);

      late TextSpan result;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) {
              result = controller.buildTextSpan(
                context: context,
                style: const TextStyle(fontSize: 14),
                withComposing: false,
              );
              return RichText(text: result);
            },
          ),
        ),
      );

      final renderedText = result.children!
          .cast<TextSpan>()
          .map((span) => span.text ?? '')
          .join();

      expect(renderedText, source);

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });

    testWidgets('updates syntax highlighting after text changes',
        (tester) async {
      final controller = SyntaxTextEditingController(text: 'final first;');

      late TextSpan result;

      Future<void> buildEditor() async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Builder(
              builder: (context) {
                result = controller.buildTextSpan(
                  context: context,
                  style: const TextStyle(fontSize: 14),
                  withComposing: false,
                );
                return RichText(text: result);
              },
            ),
          ),
        );
      }

      await buildEditor();

      controller.text = 'const second = 2;';
      await buildEditor();

      final children = result.children!.cast<TextSpan>();
      final keyword = children.firstWhere(
        (span) => span.text == 'const',
      );

      expect(keyword.style?.color, const Color(0xFFC792EA));
      expect(controller.text, 'const second = 2;');

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });

    testWidgets('preserves composing text and range', (tester) async {
      const source = 'final value';
      const composing = TextRange(start: 6, end: 11);

      final controller = SyntaxTextEditingController.fromValue(
        const TextEditingValue(
          text: source,
          selection: TextSelection.collapsed(offset: 11),
          composing: composing,
        ),
      );

      late TextSpan result;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) {
              result = controller.buildTextSpan(
                context: context,
                style: const TextStyle(fontSize: 14),
                withComposing: true,
              );
              return RichText(text: result);
            },
          ),
        ),
      );

      expect(result.toPlainText(), source);
      expect(controller.value.composing, composing);

      final composingSpan = result.children!
          .cast<TextSpan>()
          .firstWhere((span) => span.text == 'value');

      expect(
        composingSpan.style?.decoration,
        TextDecoration.underline,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });
  });
}
