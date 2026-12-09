import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:test/test.dart';

void main() {
  const analyzer = DartSyntaxDiagnosticAnalyzer();

  group('DartSyntaxDiagnosticAnalyzer', () {
    test('returns no diagnostics for valid Dart source', () {
      const source = '''
void main() {
  print('MobIDE');
}
''';

      final diagnostics = analyzer.analyze(source);

      expect(diagnostics, isEmpty);
    });

    test('detects syntax errors in invalid Dart source', () {
      const source = 'void main() {';

      final diagnostics = analyzer.analyze(source);

      expect(diagnostics, isNotEmpty);
      expect(
        diagnostics.every(
          (item) => item.severity == DiagnosticSeverity.error,
        ),
        isTrue,
      );
    });

    test('returns diagnostic ranges within source boundaries', () {
      const source = '// فارسی\nvoid main( {';

      final diagnostics = analyzer.analyze(source);

      expect(diagnostics, isNotEmpty);

      for (final diagnostic in diagnostics) {
        expect(diagnostic.startOffset, greaterThanOrEqualTo(0));
        expect(diagnostic.endOffset, lessThanOrEqualTo(source.length));
      }
    });

    test('does not throw when source contains syntax errors', () {
      expect(
        () => analyzer.analyze('void main( {'),
        returnsNormally,
      );
    });

    test('accepts an optional source path', () {
      expect(
        () => analyzer.analyze(
          'void main() {}',
          path: 'lib/main.dart',
        ),
        returnsNormally,
      );
    });
  });
}
