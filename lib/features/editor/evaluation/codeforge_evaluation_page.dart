import 'package:flutter/material.dart';
import 'package:code_forge/code_forge.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/styles/atom-one-dark.dart';

class CodeForgeEvaluationPage extends StatefulWidget {
  const CodeForgeEvaluationPage({super.key});

  @override
  State<CodeForgeEvaluationPage> createState() =>
      _CodeForgeEvaluationPageState();
}

class _CodeForgeEvaluationPageState
    extends State<CodeForgeEvaluationPage> {
  late final CodeForgeController _controller;

  @override
  void initState() {
    super.initState();

    _controller = CodeForgeController();

    _controller.text = '''
void main() {
  final appName = 'MobIDE';

  print('Welcome to \$appName');

  final numbers = [1, 2, 3, 4, 5];

  for (final number in numbers) {
    print('Number: \$number');
  }
}

class Example {
  final String name;

  const Example(this.name);

  void showMessage() {
    print('Hello \$name');
  }
}
''';
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111A27),
      appBar: AppBar(
        backgroundColor: const Color(0xFF111A27),
        title: const Text(
          'آزمایش موتور CodeForge',
          style: TextStyle(fontSize: 17),
        ),
      ),
      body: SafeArea(
        child: ColoredBox(
          color: const Color(0xFF1E2938),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: CodeForge(
              controller: _controller,
              language: langDart,
              editorTheme: atomOneDarkTheme,
              codeForgeFeatures: const CodeForgeFeatures(
                autoFocus: false,
                lineWrap: false,
                enableGutter: true,
                enableFolding: true,
                enableBracketPairMatching: true,
                enableMinimap: false,
                enableGuideLines: true,
                enableLocalSuggestions: true,
                enableKeyboardSuggestions: true,
                useSpaceAsTab: true,
              ),
              codeForgeStyling: const CodeForgeStyling(
                textStyle: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 14,
                  height: 1.6,
                  color: Color(0xFFD4D4D4),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
