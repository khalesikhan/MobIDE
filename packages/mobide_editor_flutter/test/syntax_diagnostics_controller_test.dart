import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:mobide_editor_flutter/src/diagnostics/syntax_diagnostics_controller.dart';

void main() {
  group('SyntaxDiagnosticsController', () {
    late TextEditingController textController;
    late SyntaxDiagnosticsController diagnosticsController;

    setUp(() {
      textController = TextEditingController(
        text: 'void main() {}',
      );
    });

    tearDown(() async {
      await diagnosticsController.dispose();
      textController.dispose();
    });

    test('analyzes the initial document after debounce', () async {
      textController.text = 'void main(';

      diagnosticsController = SyntaxDiagnosticsController(
        textController: textController,
        debounceDuration: const Duration(milliseconds: 20),
      );

      expect(diagnosticsController.currentDiagnostics, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(diagnosticsController.currentDiagnostics, isNotEmpty);
    });

    test('clears previous diagnostics when text changes', () async {
      textController.text = 'void main(';

      diagnosticsController = SyntaxDiagnosticsController(
        textController: textController,
        debounceDuration: const Duration(milliseconds: 20),
      );

      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(diagnosticsController.currentDiagnostics, isNotEmpty);

      textController.text = 'void main() {}';

      expect(diagnosticsController.currentDiagnostics, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(diagnosticsController.currentDiagnostics, isEmpty);
    });

    test('does not reanalyze when only selection changes', () async {
      diagnosticsController = SyntaxDiagnosticsController(
        textController: textController,
        debounceDuration: const Duration(milliseconds: 20),
      );

      final events = <List<EditorDiagnostic>>[];
      final subscription = diagnosticsController.diagnostics.listen(events.add);

      await Future<void>.delayed(const Duration(milliseconds: 40));
      final initialEventCount = events.length;

      textController.selection = const TextSelection.collapsed(offset: 4);

      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(events.length, initialEventCount);

      await subscription.cancel();
    });

    test('debounces rapid text changes and analyzes the latest text', () async {
      diagnosticsController = SyntaxDiagnosticsController(
        textController: textController,
        debounceDuration: const Duration(milliseconds: 50),
      );

      textController.text = 'void main(';
      await Future<void>.delayed(const Duration(milliseconds: 10));

      textController.text = 'void main() {';
      await Future<void>.delayed(const Duration(milliseconds: 10));

      textController.text = 'void main() {}';

      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(diagnosticsController.currentDiagnostics, isEmpty);
    });

    test('does not publish diagnostics after dispose', () async {
      diagnosticsController = SyntaxDiagnosticsController(
        textController: textController,
        debounceDuration: const Duration(milliseconds: 50),
      );

      final events = <List<EditorDiagnostic>>[];
      final subscription = diagnosticsController.diagnostics.listen(events.add);

      await diagnosticsController.dispose();

      textController.text = 'void main(';

      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(events, isEmpty);
      expect(diagnosticsController.isDisposed, isTrue);

      await subscription.cancel();
    });
  });
}
