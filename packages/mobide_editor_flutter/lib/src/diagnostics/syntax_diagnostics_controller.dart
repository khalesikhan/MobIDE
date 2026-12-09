import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

class SyntaxDiagnosticsController {
  SyntaxDiagnosticsController({
    required TextEditingController textController,
    DartSyntaxDiagnosticAnalyzer? analyzer,
    this.debounceDuration = const Duration(milliseconds: 300),
    this.path,
  })  : _textController = textController,
        _analyzer = analyzer ?? const DartSyntaxDiagnosticAnalyzer() {
    if (debounceDuration.isNegative) {
      throw ArgumentError.value(
        debounceDuration,
        'debounceDuration',
        'Must not be negative.',
      );
    }

    _lastText = textController.text;
    _textController.addListener(_handleTextChanged);
    _scheduleAnalysis();
  }

  final TextEditingController _textController;
  final DartSyntaxDiagnosticAnalyzer _analyzer;

  final Duration debounceDuration;
  final String? path;

  final StreamController<List<EditorDiagnostic>> _diagnosticsController =
      StreamController<List<EditorDiagnostic>>.broadcast();

  Timer? _debounceTimer;
  String _lastText = '';
  List<EditorDiagnostic> _diagnostics = const [];
  bool _isDisposed = false;

  Stream<List<EditorDiagnostic>> get diagnostics =>
      _diagnosticsController.stream;

  List<EditorDiagnostic> get currentDiagnostics => _diagnostics;

  bool get isDisposed => _isDisposed;

  void _handleTextChanged() {
    if (_isDisposed) return;

    final currentText = _textController.text;
    if (currentText == _lastText) return;

    _lastText = currentText;

    if (_diagnostics.isNotEmpty) {
      _diagnostics = const [];
      _diagnosticsController.add(_diagnostics);
    }

    _scheduleAnalysis();
  }

  void _scheduleAnalysis() {
    if (_isDisposed) return;

    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, _runAnalysis);
  }

  void _runAnalysis() {
    if (_isDisposed) return;

    _debounceTimer = null;

    final source = _lastText;
    final results = _analyzer.analyze(source, path: path);

    if (_isDisposed || source != _textController.text) return;

    _diagnostics = results;
    _diagnosticsController.add(results);
  }

  Future<void> dispose() async {
    if (_isDisposed) return;

    _isDisposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;

    _textController.removeListener(_handleTextChanged);

    await _diagnosticsController.close();
    _diagnostics = const [];
  }
}
