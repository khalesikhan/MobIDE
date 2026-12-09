import 'package:analyzer/dart/analysis/utilities.dart';

import 'diagnostic_severity.dart';
import 'editor_diagnostic.dart';

class DartSyntaxDiagnosticAnalyzer {
  const DartSyntaxDiagnosticAnalyzer();

  List<EditorDiagnostic> analyze(
    String source, {
    String? path,
  }) {
    final result = parseString(
      content: source,
      path: path,
      throwIfDiagnostics: false,
    );

    return List<EditorDiagnostic>.unmodifiable(
      result.errors.map(
        (error) => EditorDiagnostic(
          code: error.errorCode.name,
          message: error.message,
          severity: DiagnosticSeverity.error,
          startOffset: error.offset,
          length: error.length,
        ),
      ),
    );
  }
}
