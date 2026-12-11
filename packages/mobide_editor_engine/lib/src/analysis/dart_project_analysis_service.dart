import 'package:analyzer/dart/analysis/results.dart';
import 'package:path/path.dart' as p;

import '../diagnostics/diagnostic_severity.dart';
import '../diagnostics/editor_diagnostic.dart';
import 'dart_analysis_context_manager.dart';
import '../workspace/workspace_snapshot.dart';

/// Performs project-aware semantic analysis of Dart workspace files.
class DartProjectAnalysisService {
  DartProjectAnalysisService({
    required DartAnalysisContextManager contextManager,
  }) : _contextManager = contextManager;

  final DartAnalysisContextManager _contextManager;

  final Map<String, _AnalysisCacheEntry> _cache = {};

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

    final relativePath = p.relative(
      absolutePath,
      from: _contextManager.configuration.workspaceRoot,
    );

    final currentSource = _contextManager.snapshot.readFile(relativePath);
    final cachedEntry = _cache[relativePath];

    if (cachedEntry != null && cachedEntry.source == currentSource) {
      return cachedEntry.diagnostics;
    }

    final result = await context.currentSession.getResolvedUnit(
      absolutePath,
    );

    if (result is! ResolvedUnitResult) {
      throw StateError(
        'Analyzer could not resolve the requested Dart file.',
      );
    }

    final sourceLength = result.content.length;

    final diagnostics = List<EditorDiagnostic>.unmodifiable(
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

    _cache[relativePath] = _AnalysisCacheEntry(
      source: currentSource,
      diagnostics: diagnostics,
    );

    return diagnostics;
  }

  /// Updates the workspace snapshot and invalidates affected cached results.
  ///
  /// Returns the workspace-relative Dart paths that need reanalysis.
  Future<Set<String>> updateWorkspace(
    WorkspaceSnapshot snapshot,
  ) async {
    final affectedPaths = await _contextManager.updateSnapshot(snapshot);

    final currentPaths = snapshot.contents.keys.toSet();

    _cache.removeWhere((path, _) => !currentPaths.contains(path));

    for (final path in affectedPaths) {
      _cache.remove(path);
    }

    return affectedPaths;
  }

  /// Analyzes every Dart file in the captured workspace snapshot.
  ///
  /// Files are analyzed sequentially in sorted workspace path order.
  /// Diagnostics retain their workspace-relative file paths.
  Future<List<EditorDiagnostic>> analyzeWorkspace() async {
    final diagnostics = <EditorDiagnostic>[];

    final dartFiles = _contextManager.snapshot.files
        .where((file) => file.extension == 'dart')
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    for (final file in dartFiles) {
      final absolutePath = p.join(
        _contextManager.configuration.workspaceRoot,
        file.path,
      );

      final fileDiagnostics = await analyzeFile(absolutePath);
      diagnostics.addAll(fileDiagnostics);
    }

    return List<EditorDiagnostic>.unmodifiable(diagnostics);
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

/// Immutable cached analysis result for one workspace file.
class _AnalysisCacheEntry {
  _AnalysisCacheEntry({
    required this.source,
    required List<EditorDiagnostic> diagnostics,
  }) : diagnostics = List<EditorDiagnostic>.unmodifiable(diagnostics);

  final String source;
  final List<EditorDiagnostic> diagnostics;
}
