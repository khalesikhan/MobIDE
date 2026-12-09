import 'package:mobide_editor_engine/src/diagnostics/diagnostic_severity.dart';
import 'package:mobide_editor_engine/src/diagnostics/editor_diagnostic.dart';
import 'package:test/test.dart';

void main() {
  group('EditorDiagnostic', () {
    test('stores diagnostic properties correctly', () {
      const diagnostic = EditorDiagnostic(
        code: 'missing_semicolon',
        message: 'Expected a semicolon.',
        severity: DiagnosticSeverity.error,
        startOffset: 10,
        length: 1,
      );

      expect(diagnostic.code, 'missing_semicolon');
      expect(diagnostic.message, 'Expected a semicolon.');
      expect(diagnostic.severity, DiagnosticSeverity.error);
      expect(diagnostic.startOffset, 10);
      expect(diagnostic.length, 1);
      expect(diagnostic.endOffset, 11);
      expect(diagnostic.filePath, isNull);
    });

    test('stores an optional workspace file path', () {
      const diagnostic = EditorDiagnostic(
        code: 'undefined_identifier',
        message: 'Undefined name.',
        severity: DiagnosticSeverity.error,
        startOffset: 4,
        length: 3,
        filePath: 'lib/main.dart',
      );

      expect(diagnostic.filePath, 'lib/main.dart');
    });

    test('supports zero-length diagnostic ranges', () {
      const diagnostic = EditorDiagnostic(
        code: 'expected_token',
        message: 'Expected a token.',
        severity: DiagnosticSeverity.warning,
        startOffset: 5,
        length: 0,
      );

      expect(diagnostic.endOffset, 5);
    });

    test('compares equal diagnostics by value', () {
      const first = EditorDiagnostic(
        code: 'test',
        message: 'Test message',
        severity: DiagnosticSeverity.info,
        startOffset: 2,
        length: 3,
        filePath: 'lib/main.dart',
      );

      const second = EditorDiagnostic(
        code: 'test',
        message: 'Test message',
        severity: DiagnosticSeverity.info,
        startOffset: 2,
        length: 3,
        filePath: 'lib/main.dart',
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });

    test('treats diagnostics from different files as different', () {
      const first = EditorDiagnostic(
        code: 'undefined_identifier',
        message: 'Undefined name.',
        severity: DiagnosticSeverity.error,
        startOffset: 2,
        length: 3,
        filePath: 'lib/main.dart',
      );

      const second = EditorDiagnostic(
        code: 'undefined_identifier',
        message: 'Undefined name.',
        severity: DiagnosticSeverity.error,
        startOffset: 2,
        length: 3,
        filePath: 'lib/helper.dart',
      );

      expect(first, isNot(second));
    });

    test('detects different diagnostic severity values', () {
      const first = EditorDiagnostic(
        code: 'test',
        message: 'Test message',
        severity: DiagnosticSeverity.error,
        startOffset: 2,
        length: 3,
      );

      const second = EditorDiagnostic(
        code: 'test',
        message: 'Test message',
        severity: DiagnosticSeverity.warning,
        startOffset: 2,
        length: 3,
      );

      expect(first, isNot(second));
    });
  });
}
