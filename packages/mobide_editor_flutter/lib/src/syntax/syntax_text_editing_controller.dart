import 'package:flutter/widgets.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

class SyntaxTextEditingController extends TextEditingController {
  SyntaxTextEditingController({
    super.text,
    DartSyntaxAnalyzer? analyzer,
    Map<SyntaxTokenType, TextStyle>? styles,
  })  : _analyzer = analyzer ?? DartSyntaxAnalyzer(),
        _styles = styles ?? _defaultStyles;

  SyntaxTextEditingController.fromValue(
    TextEditingValue value, {
    DartSyntaxAnalyzer? analyzer,
    Map<SyntaxTokenType, TextStyle>? styles,
  })  : _analyzer = analyzer ?? DartSyntaxAnalyzer(),
        _styles = styles ?? _defaultStyles,
        super.fromValue(value);

  final DartSyntaxAnalyzer _analyzer;
  final Map<SyntaxTokenType, TextStyle> _styles;

  String? _analyzedText;
  List<SyntaxToken> _cachedTokens = const [];
  List<EditorDiagnostic> _diagnostics = const [];

  static const Map<SyntaxTokenType, TextStyle> _defaultStyles = {
    SyntaxTokenType.keyword: TextStyle(
      color: Color(0xFFC792EA),
      fontWeight: FontWeight.w600,
    ),
    SyntaxTokenType.identifier: TextStyle(color: Color(0xFFD4DCE7)),
    SyntaxTokenType.string: TextStyle(color: Color(0xFFC3E88D)),
    SyntaxTokenType.number: TextStyle(color: Color(0xFFF78C6C)),
    SyntaxTokenType.comment: TextStyle(
      color: Color(0xFF718096),
      fontStyle: FontStyle.italic,
    ),
    SyntaxTokenType.operator: TextStyle(color: Color(0xFF89DDFF)),
    SyntaxTokenType.punctuation: TextStyle(color: Color(0xFFBFC7D5)),
    SyntaxTokenType.plain: TextStyle(color: Color(0xFFD4DCE7)),
    SyntaxTokenType.whitespace: TextStyle(color: Color(0xFFD4DCE7)),
  };

  static const Map<DiagnosticSeverity, Color> _diagnosticColors = {
    DiagnosticSeverity.error: Color(0xFFFF5370),
    DiagnosticSeverity.warning: Color(0xFFFFCB6B),
    DiagnosticSeverity.info: Color(0xFF82AAFF),
  };

  List<EditorDiagnostic> get diagnostics => _diagnostics;

  void setDiagnostics(List<EditorDiagnostic> diagnostics) {
    _diagnostics = List<EditorDiagnostic>.unmodifiable(diagnostics);
    notifyListeners();
  }

  List<SyntaxToken> _tokensFor(String source) {
    if (_analyzedText != source) {
      _cachedTokens = _analyzer.analyze(source);
      _analyzedText = source;
    }
    return _cachedTokens;
  }

  TextStyle? _styleForRange({
    required SyntaxToken token,
    required int start,
    required int end,
  }) {
    final syntaxStyle = _styles[token.type];

    EditorDiagnostic? selectedDiagnostic;

    for (final diagnostic in _diagnostics) {
      if (diagnostic.length <= 0) continue;

      final diagnosticStart =
          diagnostic.startOffset.clamp(0, end).toInt();
      final diagnosticEnd =
          diagnostic.endOffset.clamp(0, end).toInt();

      if (diagnosticStart >= end || diagnosticEnd <= start) {
        continue;
      }

      if (selectedDiagnostic == null ||
          diagnostic.severity.index <
              selectedDiagnostic.severity.index) {
        selectedDiagnostic = diagnostic;
      }
    }

    if (selectedDiagnostic == null) return syntaxStyle;

    return (syntaxStyle ?? const TextStyle()).copyWith(
      decoration: TextDecoration.underline,
      decorationColor: _diagnosticColors[selectedDiagnostic.severity],
      decorationStyle: TextDecorationStyle.wavy,
    );
  }

  List<TextSpan> _buildStyledSpans(String source) {
    final tokens = _tokensFor(source);
    final boundaries = <int>{0, source.length};

    for (final token in tokens) {
      boundaries
        ..add(token.startOffset.clamp(0, source.length).toInt())
        ..add(token.endOffset.clamp(0, source.length).toInt());
    }

    for (final diagnostic in _diagnostics) {
      if (diagnostic.length <= 0) continue;

      boundaries
        ..add(diagnostic.startOffset.clamp(0, source.length).toInt())
        ..add(diagnostic.endOffset.clamp(0, source.length).toInt());
    }

    final offsets = boundaries.toList()..sort();
    final spans = <TextSpan>[];

    for (var i = 0; i < offsets.length - 1; i++) {
      final start = offsets[i];
      final end = offsets[i + 1];

      if (start >= end) continue;

      final token = tokens.firstWhere(
        (item) => item.startOffset <= start && item.endOffset >= end,
        orElse: () => SyntaxToken(
          lexeme: source.substring(start, end),
          startOffset: start,
          endOffset: end,
          type: SyntaxTokenType.plain,
        ),
      );

      spans.add(
        TextSpan(
          text: source.substring(start, end),
          style: _styleForRange(
            token: token,
            start: start,
            end: end,
          ),
        ),
      );
    }

    return spans;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final composing = value.composing;

    if (withComposing &&
        composing.isValid &&
        !composing.isCollapsed) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }

    final source = text;

    if (source.isEmpty) {
      return TextSpan(style: style, text: source);
    }

    return TextSpan(
      style: style,
      children: _buildStyledSpans(source),
    );
  }
}
