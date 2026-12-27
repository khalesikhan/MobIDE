import 'package:material_ui/material_ui.dart';

class CodeEditorSurface extends StatefulWidget {
  const CodeEditorSurface({
    super.key,
    required this.controller,
    required this.focusNode,
    this.autofocus = true,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;

  static const double _fontSize = 14;
  static const double _lineHeight = 22.0 / _fontSize;
  static const double _lineExtent = _fontSize * _lineHeight;
  static const StrutStyle _lineStrut = StrutStyle(
    fontFamily: 'monospace',
    fontSize: _fontSize,
    height: _lineHeight,
    forceStrutHeight: true,
  );
  static const Color _editorColor = Color(0xFF1E2938);
  static const Color _textColor = Color(0xFFD4DCE7);
  static const Color _gutterColor = Color(0xFF182333);
  static const Color _mutedColor = Color(0xFF718096);
  static const Color _accentColor = Color(0xFFFF7547);

  @override
  State<CodeEditorSurface> createState() => _CodeEditorSurfaceState();
}

class _CodeEditorSurfaceState extends State<CodeEditorSurface> {
  final ScrollController _editorScrollController = ScrollController();
  final ScrollController _gutterScrollController = ScrollController();

  bool _isSynchronizingScroll = false;
  int _lineCount = 1;

  double get _gutterWidth {
    final digitCount = _lineCount.toString().length;
    final requiredWidth =
        digitCount * CodeEditorSurface._fontSize * 0.6 + 18;
    return requiredWidth > 48 ? requiredWidth : 48;
  }

  @override
  void initState() {
    super.initState();
    _lineCount = _countLines(widget.controller.text);
    widget.controller.addListener(_handleTextChanged);
    _editorScrollController.addListener(_syncGutterScroll);
    _gutterScrollController.addListener(_syncEditorScroll);
  }

  @override
  void didUpdateWidget(covariant CodeEditorSurface oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleTextChanged);
      widget.controller.addListener(_handleTextChanged);
      _lineCount = _countLines(widget.controller.text);
    }
  }

  int _countLines(String text) {
    return RegExp(r'\r\n|\r|\n').allMatches(text).length + 1;
  }

  void _handleTextChanged() {
    final nextCount = _countLines(widget.controller.text);
    if (nextCount == _lineCount || !mounted) return;

    setState(() {
      _lineCount = nextCount;
    });
  }

  void _syncGutterScroll() {
    _synchronize(
      source: _editorScrollController,
      target: _gutterScrollController,
    );
  }

  void _syncEditorScroll() {
    _synchronize(
      source: _gutterScrollController,
      target: _editorScrollController,
    );
  }

  void _synchronize({
    required ScrollController source,
    required ScrollController target,
  }) {
    if (_isSynchronizingScroll ||
        !source.hasClients ||
        !target.hasClients) {
      return;
    }

    final sourcePosition = source.position;
    final targetPosition = target.position;
    if (!sourcePosition.hasContentDimensions ||
        !targetPosition.hasContentDimensions) {
      return;
    }

    final offset = sourcePosition.pixels
        .clamp(targetPosition.minScrollExtent, targetPosition.maxScrollExtent)
        .toDouble();

    if ((targetPosition.pixels - offset).abs() < 0.5) return;

    _isSynchronizingScroll = true;
    try {
      target.jumpTo(offset);
    } finally {
      _isSynchronizingScroll = false;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleTextChanged);
    _editorScrollController
      ..removeListener(_syncGutterScroll)
      ..dispose();
    _gutterScrollController
      ..removeListener(_syncEditorScroll)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: CodeEditorSurface._editorColor,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            key: const ValueKey('line-number-gutter'),
            width: _gutterWidth,
            child: ColoredBox(
              color: CodeEditorSurface._gutterColor,
              child: ListView.builder(
                controller: _gutterScrollController,
                padding: const EdgeInsets.only(top: 16, bottom: 16),
                itemExtent: CodeEditorSurface._lineExtent,
                itemCount: _lineCount,
                itemBuilder: (context, index) {
                  return Padding(
                    key: ValueKey('line-number-row-$index'),
                    padding: const EdgeInsets.only(right: 10),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${index + 1}',
                        strutStyle: CodeEditorSurface._lineStrut,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: CodeEditorSurface._fontSize,
                          height: CodeEditorSurface._lineHeight,
                          color: CodeEditorSurface._mutedColor,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: widget.focusNode,
              scrollController: _editorScrollController,
              autofocus: widget.autofocus,
              expands: true,
              minLines: null,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              textAlignVertical: TextAlignVertical.top,
              strutStyle: CodeEditorSurface._lineStrut,
              autocorrect: false,
              enableSuggestions: false,
              showCursor: true,
              cursorColor: CodeEditorSurface._accentColor,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: CodeEditorSurface._fontSize,
                height: CodeEditorSurface._lineHeight,
                color: CodeEditorSurface._textColor,
              ),
              decoration: const InputDecoration(
                filled: true,
                fillColor: CodeEditorSurface._editorColor,
                contentPadding: EdgeInsets.fromLTRB(8, 16, 16, 16),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
