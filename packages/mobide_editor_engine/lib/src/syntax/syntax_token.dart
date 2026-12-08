import 'syntax_token_type.dart';

class SyntaxToken {
  const SyntaxToken({
    required this.lexeme,
    required this.startOffset,
    required this.endOffset,
    required this.type,
  })  : assert(startOffset >= 0),
        assert(endOffset >= startOffset);

  final String lexeme;
  final int startOffset;
  final int endOffset;
  final SyntaxTokenType type;

  int get length => endOffset - startOffset;

  @override
  bool operator ==(Object other) =>
      other is SyntaxToken &&
      other.lexeme == lexeme &&
      other.startOffset == startOffset &&
      other.endOffset == endOffset &&
      other.type == type;

  @override
  int get hashCode =>
      Object.hash(lexeme, startOffset, endOffset, type);
}
