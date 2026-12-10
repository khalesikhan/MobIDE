import 'package:analyzer/dart/analysis/results.dart';
import 'package:path/path.dart' as p;

import '../diagnostics/diagnostic_severity.dart';
import '../diagnostics/editor_diagnostic.dart';
import 'dart_analysis_context_manager.dart';

/// Performs project-aware semantic analysis of Dart workspace files.
class DartProjectAnalysisService {
  const DartProjectAnalysisService({
    required DartAnalysisContextManager contextManager,
  }) : _contextManager = contextManager;

  final DartAnalysisContextManager _contextManager;

  /// Analyzes one Dart file and returns its syntax and semantic diagnostics.
  Future<List<EditorDiagnostic>> analyzeFile(
    String absolutePath,
  ) async {
    if (p.extension(absolutePath) != '.dart') {
      throw ArgumentError.value(
        absolutePath,
        'absolutePath',
        'Only Dart files can be analyzed.',
      );
    }

    final context = _contextManager.contextFor(absolutePath);
    final result = await context.currentSession.getResolvedUnit(
      absolutePath,
    );

    if (result is! ResolvedUnitResult) {
      throw StateError(
        'Analyzer could not resolve the requested Dart file.',
      );
    }

    final relativePath = p.relative(
      absolutePath,
      from: _contextManager.configuration.workspaceRoot,
    );

    final sourceLength = result.content.length;

    return List<EditorDiagnostic>.unmodifiable(
      result.errors.map((error) {
        final startOffset = error.offset
            .clamp(0, sourceLength)
            .toInt();

        final endOffset = (error.offset + error.length)
            .clamp(startOffset, sourceLength)
            .toInt();

        return EditorDiagnostic(
          code: error.errorCode.name,
          message: error.message,
          severity: _mapSeverity(error.errorCode.errorSeverity.name),
          startOffset: startOffset,
          length: endOffset - startOffset,
          filePath: relativePath,
        );
      }),
    );
  }

  DiagnosticSeverity _mapSeverity(String severity) {
    switch (severity.toUpperCase()) {
      case 'ERROR':
        return DiagnosticSeverity.error;
      case 'WARNING':
        return DiagnosticSeverity.warning;
      case 'INFO':
        return DiagnosticSeverity.info;
      default:
        return DiagnosticSeverity.info;
    }
  }
}
