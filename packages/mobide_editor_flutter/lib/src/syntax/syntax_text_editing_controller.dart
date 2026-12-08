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

  List<SyntaxToken> _tokensFor(String source) {
    if (_analyzedText != source) {
      _cachedTokens = _analyzer.analyze(source);
      _analyzedText = source;
    }
    return _cachedTokens;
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

    final tokens = _tokensFor(source);

    return TextSpan(
      style: style,
      children: [
        for (final token in tokens)
          TextSpan(
            text: token.lexeme,
            style: _styles[token.type],
          ),
      ],
    );
  }
}
