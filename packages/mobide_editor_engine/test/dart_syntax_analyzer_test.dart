import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:test/test.dart';

void main() {
  group('DartSyntaxAnalyzer', () {
    final analyzer = DartSyntaxAnalyzer();

    test('recognizes keywords and identifiers', () {
      final tokens = analyzer.analyze('final appName = value;');

      expect(tokens[0].type, SyntaxTokenType.keyword);
      expect(tokens[2].type, SyntaxTokenType.identifier);
      expect(tokens[4].type, SyntaxTokenType.operator);
      expect(tokens[6].type, SyntaxTokenType.identifier);
    });

    test('recognizes normal, raw and triple quoted strings', () {
      final source = "final a = 'hello'; final b = r'raw'; final c = " +
          '"""multi\nline"""' +
          ';';

      final strings = analyzer
          .analyze(source)
          .where((token) => token.type == SyntaxTokenType.string)
          .toList();

      expect(strings, hasLength(3));
      expect(strings[0].lexeme, "'hello'");
      expect(strings[1].lexeme, "r'raw'");
      expect(strings[2].lexeme, contains('multi'));
    });

    test('handles escaped quotes in triple quoted strings', () {
      const stringSource = r'"""before \""" after"""';
      const source = '$stringSource + value;';

      final tokens = analyzer.analyze(source);
      final stringToken = tokens.first;
      final valueToken = tokens.firstWhere(
        (token) => token.lexeme == 'value',
      );

      expect(stringToken.type, SyntaxTokenType.string);
      expect(stringToken.lexeme, stringSource);
      expect(valueToken.type, SyntaxTokenType.identifier);
      expect(tokens.map((token) => token.lexeme).join(), source);
    });

    test('recognizes the base keyword', () {
      final tokens = analyzer.analyze('base class Example {}');

      expect(tokens.first.lexeme, 'base');
      expect(tokens.first.type, SyntaxTokenType.keyword);
    });

    test('preserves backslashes in raw strings', () {
      const source = r"final path = r'C:\new\folder';";
      final tokens = analyzer.analyze(source);
      final stringToken = tokens.firstWhere(
        (token) => token.type == SyntaxTokenType.string,
      );

      expect(stringToken.lexeme, r"r'C:\new\folder'");
      expect(tokens.map((token) => token.lexeme).join(), source);
    });

    test('recognizes integer division operators', () {
      final tokens = analyzer.analyze('var a = 10 ~/ 3; a ~/= 2;');

      expect(
        tokens
            .where((t) => t.type == SyntaxTokenType.operator)
            .map((t) => t.lexeme),
        ['=', '~/', '~/='],
      );
    });

    test('recognizes numbers and operators', () {
      final tokens = analyzer.analyze(
        'var x = 12.5 + 0xFF + 0b1010 + 0B10;',
      );

      expect(
        tokens
            .where((t) => t.type == SyntaxTokenType.number)
            .map((t) => t.lexeme),
        ['12.5', '0xFF', '0b1010', '0B10'],
      );

      expect(
        tokens
            .where((t) => t.type == SyntaxTokenType.operator)
            .map((t) => t.lexeme),
        ['=', '+', '+', '+'],
      );
    });

    test('recognizes line, block and nested block comments', () {
      final tokens = analyzer.analyze(
        'a // line\n/* outer /* inner */ end */ b',
      );

      final comments =
          tokens.where((t) => t.type == SyntaxTokenType.comment).toList();

      expect(comments, hasLength(2));
      expect(comments.first.lexeme, '// line');
      expect(comments.last.lexeme, contains('inner'));
    });

    test('preserves every source character and exact offsets', () {
      const source = 'void main() {\n  print("سلام"); // test\n}\n';
      final tokens = analyzer.analyze(source);

      expect(tokens.map((t) => t.lexeme).join(), source);

      var offset = 0;
      for (final token in tokens) {
        expect(token.startOffset, offset);
        expect(
          token.endOffset,
          token.startOffset + token.lexeme.length,
        );
        offset = token.endOffset;
      }

      expect(offset, source.length);
    });

    test('recognizes Persian identifiers', () {
      final tokens = analyzer.analyze('final نام_برنامه = 1;');

      final identifier = tokens.firstWhere(
        (token) => token.lexeme == 'نام_برنامه',
      );

      expect(identifier.type, SyntaxTokenType.identifier);
    });

    test('preserves emoji as a complete plain token', () {
      const source = '🙂';
      final tokens = analyzer.analyze(source);

      expect(tokens, hasLength(1));
      expect(tokens.single.lexeme, source);
      expect(tokens.single.length, source.length);
      expect(tokens.single.type, SyntaxTokenType.plain);
    });

    test('handles empty source', () {
      expect(analyzer.analyze(''), isEmpty);
    });

    test('returns an immutable token list', () {
      final tokens = analyzer.analyze('var x = 1;');
      expect(
        () => tokens.add(tokens.first),
        throwsUnsupportedError,
      );
    });
  });
}
