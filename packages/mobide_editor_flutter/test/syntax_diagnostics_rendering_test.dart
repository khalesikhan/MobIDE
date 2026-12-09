import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:mobide_editor_flutter/mobide_editor_flutter.dart';

void main() {
  group('Syntax diagnostics rendering', () {
    testWidgets('renders error with red wavy underline', (tester) async {
      final controller = SyntaxTextEditingController(
        text: 'final value = 42;',
      );

      controller.setDiagnostics([
        const EditorDiagnostic(
          code: 'test_error',
          message: 'Test error',
          severity: DiagnosticSeverity.error,
          startOffset: 6,
          length: 5,
        ),
      ]);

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

      final spans = result.children!.cast<TextSpan>();
      final errorSpan = spans.firstWhere((span) => span.text == 'value');

      expect(errorSpan.style?.decoration, TextDecoration.underline);
      expect(
        errorSpan.style?.decorationStyle,
        TextDecorationStyle.wavy,
      );
      expect(
        errorSpan.style?.decorationColor,
        const Color(0xFFFF5370),
      );

      final keywordSpan = spans.firstWhere((span) => span.text == 'final');
      expect(keywordSpan.style?.color, const Color(0xFFC792EA));
      expect(keywordSpan.style?.decoration, isNull);

      expect(result.toPlainText(), 'final value = 42;');

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });

    testWidgets('preserves syntax color under diagnostic underline',
        (tester) async {
      final controller = SyntaxTextEditingController(
        text: "final value = 'hello';",
      );

      controller.setDiagnostics([
        const EditorDiagnostic(
          code: 'test_warning',
          message: 'Test warning',
          severity: DiagnosticSeverity.warning,
          startOffset: 15,
          length: 5,
        ),
      ]);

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

      final spans = result.children!.cast<TextSpan>();
      final warningSpan = spans.firstWhere((span) => span.text == 'hello');

      expect(warningSpan.style?.color, const Color(0xFFC3E88D));
      expect(warningSpan.style?.decoration, TextDecoration.underline);
      expect(
        warningSpan.style?.decorationStyle,
        TextDecorationStyle.wavy,
      );
      expect(
        warningSpan.style?.decorationColor,
        const Color(0xFFFFCB6B),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });

    testWidgets('does not underline zero-length diagnostics',
        (tester) async {
      final controller = SyntaxTextEditingController(text: 'void main()');

      controller.setDiagnostics([
        const EditorDiagnostic(
          code: 'eof_error',
          message: 'Expected declaration',
          severity: DiagnosticSeverity.error,
          startOffset: 11,
          length: 0,
        ),
      ]);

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

      expect(
        result.children!.cast<TextSpan>().every(
              (span) => span.style?.decoration != TextDecoration.underline,
            ),
        isTrue,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });
  });
}
