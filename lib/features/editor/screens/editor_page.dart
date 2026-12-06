import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import '../adapters/flutter_text_editor_adapter.dart';

class EditorPage extends StatefulWidget {
  const EditorPage({super.key});

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  static const _initialCode = '''void main() {
  final appName = 'MobIDE';
  print('Welcome to \$appName');
}
''';

  late final EditorController _engine;
  late final FlutterTextEditorAdapter _adapter;

  @override
  void initState() {
    super.initState();

    _engine = EditorController(
      document: const EditorDocument(
        id: 'main.dart',
        text: _initialCode,
      ),
    );

    _adapter = FlutterTextEditorAdapter();
    unawaited(_adapter.attach(_engine));
  }

  Future<void> _disposeEditor() async {
    await _adapter.detach();
    await _engine.dispose();
  }

  @override
  void dispose() {
    unawaited(_disposeEditor());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111A27),
      appBar: AppBar(
        backgroundColor: const Color(0xFF111A27),
        title: const Text(
          'MobIDE',
          style: TextStyle(fontSize: 17),
        ),
        actions: [
          StreamBuilder<EditorDocument>(
            stream: _engine.documentChanges,
            initialData: _engine.document,
            builder: (context, snapshot) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Undo',
                    onPressed: _engine.canUndo ? _engine.undo : null,
                    icon: const Icon(Icons.undo_rounded),
                  ),
                  IconButton(
                    tooltip: 'Redo',
                    onPressed: _engine.canRedo ? _engine.redo : null,
                    icon: const Icon(Icons.redo_rounded),
                  ),
                ],
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ColoredBox(
          color: const Color(0xFF1E2938),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: _adapter.textController,
              expands: true,
              minLines: null,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textAlignVertical: TextAlignVertical.top,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 14,
                height: 1.6,
                color: Color(0xFFD4D4D4),
              ),
              decoration: const InputDecoration(
                contentPadding: EdgeInsets.all(16),
                border: InputBorder.none,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
