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

  late final SyntaxDiagnosticsController _diagnosticsController;
  late final StreamSubscription<List<EditorDiagnostic>>
      _diagnosticsSubscription;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final FocusNode _editorFocusNode = FocusNode();

  bool _showSearchPanel = false;
  bool _showProblemsPanel = false;
  ProblemsPanelPosition _problemsPanelPosition =
      ProblemsPanelPosition.bottom;
  double _problemsPanelHeight = 230;
  double _problemsPanelWidth = 300;
  List<EditorDiagnostic> _diagnostics = const [];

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
    unawaited(_adapter.attach(_engine));
    _textController = _adapter.textController;

    _diagnosticsController = SyntaxDiagnosticsController(
      textController: _textController,
      path: 'main.dart',
    );

    _diagnosticsSubscription =
        _diagnosticsController.diagnostics.listen((diagnostics) {
      if (!mounted) return;
      _adapter.updateDiagnostics(diagnostics);
      setState(() {
        _diagnostics = List<EditorDiagnostic>.unmodifiable(diagnostics);
      });
    });
  }

  Future<void> _releaseEditor() async {
    await _diagnosticsSubscription.cancel();
    await _diagnosticsController.dispose();
    await _adapter.detach();
    await _engine.dispose();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _replaceController.dispose();
    _editorFocusNode.dispose();

    unawaited(_releaseEditor());

    super.dispose();
  }

  void _toggleSearchPanel() {
    setState(() {
      _showSearchPanel = !_showSearchPanel;
    });
  }

  void _toggleProblemsPanel() {
    setState(() {
      _showProblemsPanel = !_showProblemsPanel;
    });
  }

  void _selectDiagnostic(EditorDiagnostic diagnostic) {
    final text = _textController.text;
    final start = diagnostic.startOffset.clamp(0, text.length).toInt();
    final end = diagnostic.endOffset.clamp(start, text.length).toInt();

    _textController.selection = TextSelection(
      baseOffset: start,
      extentOffset: end,
    );
    _editorFocusNode.requestFocus();
  }

  void _findNext() {
    final query = _searchController.text;
    if (query.isEmpty) return;

    if (_engine.findNext(query)) {
      _editorFocusNode.requestFocus();
    }
  }

  void _findPrevious() {
    final query = _searchController.text;
    if (query.isEmpty) return;

    if (_engine.findPrevious(query)) {
      _editorFocusNode.requestFocus();
    }
  }

  void _replaceCurrent() {
    final query = _searchController.text;
    if (query.isEmpty) return;

    _engine.replaceCurrent(
      query,
      _replaceController.text,
    );
  }

  void _replaceAll() {
    final query = _searchController.text;
    if (query.isEmpty) return;

    _engine.replaceAll(
      query,
      _replaceController.text,
    );
  }

  void _toggleComment() {
    _engine.toggleLineComment(prefix: '//');
  }

  Widget _buildSearchPanel() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 10,
      ),
      color: _backgroundColor,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _findNext(),
                  style: const TextStyle(
                    color: _textColor,
                    fontSize: 14,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Find',
                    hintStyle: TextStyle(color: Colors.white54),
                    filled: true,
                    fillColor: _editorColor,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Previous match',
                onPressed: _findPrevious,
                icon: const Icon(
                  Icons.keyboard_arrow_up_rounded,
                  color: Colors.white,
                ),
              ),
              IconButton(
                tooltip: 'Next match',
                onPressed: _findNext,
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: Colors.white,
                ),
              ),
              IconButton(
                tooltip: 'Close search',
                onPressed: _toggleSearchPanel,
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _replaceController,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _replaceCurrent(),
                  style: const TextStyle(
                    color: _textColor,
                    fontSize: 14,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Replace with',
                    hintStyle: TextStyle(color: Colors.white54),
                    filled: true,
                    fillColor: _editorColor,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Replace current',
                onPressed: _replaceCurrent,
                icon: const Icon(
                  Icons.find_replace_rounded,
                  color: _accentColor,
                ),
              ),
              IconButton(
                tooltip: 'Replace all',
                onPressed: _replaceAll,
                icon: const Icon(
                  Icons.done_all_rounded,
                  color: _accentColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(
        backgroundColor: _backgroundColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Find and Replace',
            onPressed: _toggleSearchPanel,
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: 'Problems',
            onPressed: _toggleProblemsPanel,
            icon: Badge(
              isLabelVisible: _diagnostics.isNotEmpty,
              label: Text('${_diagnostics.length}'),
              child: Icon(
                _showProblemsPanel
                    ? Icons.warning_amber_rounded
                    : Icons.warning_amber_outlined,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Comment / Uncomment lines',
            onPressed: _toggleComment,
            icon: const Icon(Icons.comment_outlined),
          ),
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
            child: Column(
              children: [
                if (_showSearchPanel) _buildSearchPanel(),
                Expanded(
                  child: _showProblemsPanel
                      ? ProblemsPanelDock(
                          position: _problemsPanelPosition,
                          height: _problemsPanelHeight,
                          width: _problemsPanelWidth,
                          onPositionChanged: (position) {
                            setState(() {
                              _problemsPanelPosition = position;
                            });
                          },
                          onHeightChanged: (height) {
                            setState(() {
                              _problemsPanelHeight = height;
                            });
                          },
                          onWidthChanged: (width) {
                            setState(() {
                              _problemsPanelWidth = width;
                            });
                          },
                          editor: TextField(
                            controller: _textController,
                            focusNode: _editorFocusNode,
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
                          panel: ProblemsPanel(
                            diagnostics: _diagnostics,
                            source: _textController.text,
                            onDiagnosticSelected: _selectDiagnostic,
                          ),
                        )
                      : TextField(
                          controller: _textController,
                          focusNode: _editorFocusNode,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
