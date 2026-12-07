import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobide_editor_flutter/mobide_editor_flutter.dart';

class EditorPage extends StatefulWidget {
  const EditorPage({super.key});

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  static const _backgroundColor = Color(0xFF111A27);
  static const _editorColor = Color(0xFF1E2938);
  static const _textColor = Color(0xFFD4DCE7);
  static const _accentColor = Color(0xFFFF7547);

  late final EditorController _engine;
  late final FlutterTextEditorAdapter _adapter;
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();

    _engine = EditorController(
      document: const EditorDocument(
        id: 'mobide-welcome',
        text: '''void main() {
  final appName = 'MobIDE';
  print('Welcome to \$appName');
}''',
      ),
    );

    _adapter = FlutterTextEditorAdapter();

    // attach initializes the adapter before its Future completes.
    unawaited(_adapter.attach(_engine));

    _textController = _adapter.textController;
  }

  Future<void> _releaseEditor() async {
    await _adapter.detach();
    await _engine.dispose();
  }

  @override
  void dispose() {
    unawaited(_releaseEditor());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(
        backgroundColor: _backgroundColor,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'MobIDE - Editor',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          StreamBuilder<EditorHistoryState>(
            stream: _engine.historyChanges,
            initialData: _engine.historyState,
            builder: (context, snapshot) {
              final history = snapshot.data ?? _engine.historyState;

              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Undo',
                    onPressed: history.canUndo ? _engine.undo : null,
                    icon: const Icon(Icons.undo_rounded),
                  ),
                  IconButton(
                    tooltip: 'Redo',
                    onPressed: history.canRedo ? _engine.redo : null,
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
          color: _editorColor,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: _textController,
              autofocus: true,
              expands: true,
              minLines: null,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              textAlignVertical: TextAlignVertical.top,
              autocorrect: false,
              enableSuggestions: false,
              showCursor: true,
              cursorColor: _accentColor,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 14,
                height: 1.6,
                color: _textColor,
              ),
              decoration: const InputDecoration(
                filled: true,
                fillColor: _editorColor,
                contentPadding: EdgeInsets.all(16),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
