import 'syntax_token.dart';
import 'syntax_token_type.dart';

class DartSyntaxAnalyzer {
  static final RegExp _identifierStartPattern =
      RegExp(r'[$_\p{ID_Start}]', unicode: true);

  static final RegExp _identifierPartPattern =
      RegExp(r'[$\p{ID_Continue}]', unicode: true);

  static const Set<String> _keywords = {
    'abstract',
    'as',
    'assert',
    'async',
    'await',
    'break',
    'base',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'covariant',
    'default',
    'deferred',
    'do',
    'dynamic',
    'else',
    'enum',
    'export',
    'extends',
    'extension',
    'external',
    'factory',
    'false',
    'final',
    'finally',
    'for',
    'get',
    'hide',
    'if',
    'implements',
    'import',
    'in',
    'interface',
    'is',
    'late',
    'library',
    'mixin',
    'new',
    'null',
    'of',
    'on',
    'operator',
    'part',
    'required',
    'rethrow',
    'return',
    'sealed',
    'set',
    'show',
    'static',
    'super',
    'switch',
    'sync',
    'this',
    'throw',
    'true',
    'try',
    'typedef',
    'var',
    'void',
    'while',
    'with',
    'yield',
  };

  static const List<String> _operators = [
    '>>>=',
    '>>>',
    '~/=',
    '??=',
    '<<=',
    '>>=',
    '...',
    '?..',
    '==',
    '!=',
    '<=',
    '>=',
    '&&',
    '||',
    '++',
    '--',
    '+=',
    '-=',
    '*=',
    '/=',
    '%=',
    '&=',
    '|=',
    '^=',
    '<<',
    '>>',
    '~/',
    '??',
    '?.',
    '=>',
    '..',
    '+',
    '-',
    '*',
    '/',
    '%',
    '=',
    '<',
    '>',
    '!',
    '~',
    '&',
    '|',
    '^',
    '?',
  ];

  List<SyntaxToken> analyze(String source) {
    final tokens = <SyntaxToken>[];
    var i = 0;

    void add(int start, int end, SyntaxTokenType type) {
      if (end <= start) return;
      tokens.add(SyntaxToken(
        lexeme: source.substring(start, end),
        startOffset: start,
        endOffset: end,
        type: type,
      ));
    }

    while (i < source.length) {
      final start = i;
      final unit = source.codeUnitAt(i);

      if (_isWhitespace(unit)) {
        i++;
        while (i < source.length && _isWhitespace(source.codeUnitAt(i))) {
          i++;
        }
        add(start, i, SyntaxTokenType.whitespace);
        continue;
      }

      if (source.startsWith('//', i)) {
        i += 2;
        while (i < source.length &&
            source.codeUnitAt(i) != 10 &&
            source.codeUnitAt(i) != 13) {
          i++;
        }
        add(start, i, SyntaxTokenType.comment);
        continue;
      }

      if (source.startsWith('/*', i)) {
        i += 2;
        var depth = 1;
        while (i < source.length && depth > 0) {
          if (source.startsWith('/*', i)) {
            depth++;
            i += 2;
          } else if (source.startsWith('*/', i)) {
            depth--;
            i += 2;
          } else {
            i++;
          }
        }
        add(start, i, SyntaxTokenType.comment);
        continue;
      }

      var quoteOffset = i;
      var isRawString = false;
      if ((unit == 114 || unit == 82) &&
          i + 1 < source.length &&
          _isQuote(source.codeUnitAt(i + 1))) {
        quoteOffset++;
        isRawString = true;
      }

      if (_isQuote(source.codeUnitAt(quoteOffset))) {
        final quote = source.codeUnitAt(quoteOffset);
        final triple = quoteOffset + 2 < source.length &&
            source.codeUnitAt(quoteOffset + 1) == quote &&
            source.codeUnitAt(quoteOffset + 2) == quote;

        i = quoteOffset + (triple ? 3 : 1);

        while (i < source.length) {
          if (triple) {
            if (i + 2 < source.length &&
                source.codeUnitAt(i) == quote &&
                source.codeUnitAt(i + 1) == quote &&
                source.codeUnitAt(i + 2) == quote) {
              i += 3;
              break;
            }
          } else if (source.codeUnitAt(i) == quote) {
            i++;
            break;
          }

          if (!isRawString &&
              source.codeUnitAt(i) == 92 &&
              i + 1 < source.length) {
            i += 2;
          } else {
            i++;
          }
        }

        add(start, i, SyntaxTokenType.string);
        continue;
      }

      final identifierStart = _identifierStartPattern.matchAsPrefix(source, i);

      if (identifierStart != null) {
        i = identifierStart.end;

        while (i < source.length) {
          final identifierPart =
              _identifierPartPattern.matchAsPrefix(source, i);
          if (identifierPart == null) break;
          i = identifierPart.end;
        }

        final word = source.substring(start, i);
        add(
          start,
          i,
          _keywords.contains(word)
              ? SyntaxTokenType.keyword
              : SyntaxTokenType.identifier,
        );
        continue;
      }

      if (_isDigit(unit)) {
        i = _scanNumber(source, i);
        add(start, i, SyntaxTokenType.number);
        continue;
      }

      String? matchedOperator;
      for (final operator in _operators) {
        if (source.startsWith(operator, i)) {
          matchedOperator = operator;
          break;
        }
      }

      if (matchedOperator != null) {
        i += matchedOperator.length;
        add(start, i, SyntaxTokenType.operator);
        continue;
      }

      if ('()[]{}.,;:@'.codeUnits.contains(unit)) {
        i++;
        add(start, i, SyntaxTokenType.punctuation);
        continue;
      }

      final firstUnit = source.codeUnitAt(i);
      final isHighSurrogate = firstUnit >= 0xD800 && firstUnit <= 0xDBFF;
      final hasLowSurrogate = i + 1 < source.length &&
          source.codeUnitAt(i + 1) >= 0xDC00 &&
          source.codeUnitAt(i + 1) <= 0xDFFF;

      i += isHighSurrogate && hasLowSurrogate ? 2 : 1;
      add(start, i, SyntaxTokenType.plain);
    }

    return List.unmodifiable(tokens);
  }

  static int _scanNumber(String source, int offset) {
    var i = offset;

    if (i + 1 < source.length &&
        source.codeUnitAt(i) == 48 &&
        'bB'.codeUnits.contains(source.codeUnitAt(i + 1))) {
      i += 2;
      while (i < source.length &&
          (source.codeUnitAt(i) == 48 ||
              source.codeUnitAt(i) == 49 ||
              source.codeUnitAt(i) == 95)) {
        i++;
      }
      return i;
    }

    if (i + 1 < source.length &&
        source.codeUnitAt(i) == 48 &&
        'xX'.codeUnits.contains(source.codeUnitAt(i + 1))) {
      i += 2;
      while (i < source.length &&
          (_isHexDigit(source.codeUnitAt(i)) || source.codeUnitAt(i) == 95)) {
        i++;
      }
      return i;
    }

    while (i < source.length &&
        (_isDigit(source.codeUnitAt(i)) || source.codeUnitAt(i) == 95)) {
      i++;
    }

    if (i + 1 < source.length &&
        source.codeUnitAt(i) == 46 &&
        _isDigit(source.codeUnitAt(i + 1))) {
      i++;
      while (i < source.length &&
          (_isDigit(source.codeUnitAt(i)) || source.codeUnitAt(i) == 95)) {
        i++;
      }
    }

    if (i < source.length && 'eE'.codeUnits.contains(source.codeUnitAt(i))) {
      var exponent = i + 1;

      if (exponent < source.length &&
          '+-'.codeUnits.contains(source.codeUnitAt(exponent))) {
        exponent++;
      }

      final digitsStart = exponent;

      while (exponent < source.length &&
          (_isDigit(source.codeUnitAt(exponent)) ||
              source.codeUnitAt(exponent) == 95)) {
        exponent++;
      }

      if (exponent > digitsStart) {
        i = exponent;
      }
    }

    return i;
  }

  static bool _isWhitespace(int unit) =>
      unit == 32 || unit == 9 || unit == 10 || unit == 13;

  static bool _isQuote(int unit) => unit == 34 || unit == 39;

  static bool _isDigit(int unit) => unit >= 48 && unit <= 57;

  static bool _isHexDigit(int unit) =>
      _isDigit(unit) ||
      (unit >= 65 && unit <= 70) ||
      (unit >= 97 && unit <= 102);
}
