import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'editor_engine_adapter.dart';
import '../syntax/syntax_text_editing_controller.dart';

class FlutterTextEditorAdapter implements EditorEngineAdapter {
  EditorController? _engine;
  TextEditingController? _textController;

  StreamSubscription<EditorDocument>? _documentSubscription;
  StreamSubscription<EditorSelection>? _selectionSubscription;

  TextEditingValue _lastValue = TextEditingValue.empty;
  bool _isSyncing = false;
  bool _isDetached = false;

  TextEditingController get textController {
    final controller = _textController;
    if (controller == null || _isDetached) {
      throw StateError('Editor adapter is not attached.');
    }
    return controller;
  }

  @override
  String get adapterName => 'FlutterTextEditorAdapter';

  @override
  Future<void> attach(EditorController controller) async {
    if (_engine != null || _isDetached) {
      throw StateError('Adapter can only be attached once.');
    }

    _engine = controller;
    final initialText = controller.document.text;
    final initialSelection = controller.selection;
    _textController = SyntaxTextEditingController.fromValue(
      TextEditingValue(
        text: initialText,
        selection: TextSelection(
          baseOffset: initialSelection.baseOffset,
          extentOffset: initialSelection.extentOffset,
        ),
      ),
    );

    _lastValue = _textController!.value;

    _textController!.addListener(_handleFlutterValueChanged);

    _documentSubscription = controller.documentChanges.listen(
      _handleDocumentChanged,
    );

    _selectionSubscription = controller.selectionChanges.listen(
      _handleSelectionChanged,
    );
  }

  void _handleFlutterValueChanged() {
    if (_isSyncing || _isDetached) return;

    final engine = _engine;
    final textController = _textController;

    if (engine == null || textController == null) return;

    final currentValue = textController.value;
    final previousValue = _lastValue;

    if (currentValue.text != previousValue.text) {
      _applyTextChange(
        engine,
        previousValue,
        currentValue,
      );
    } else if (currentValue.selection != previousValue.selection) {
      _applySelectionChange(engine, currentValue.selection);
    }

    _lastValue = currentValue;
  }

  void _applyTextChange(
    EditorController engine,
    TextEditingValue previous,
    TextEditingValue current,
  ) {
    final oldText = previous.text;
    final newText = current.text;
    final oldSelection = previous.selection;
    final isComposing =
        current.composing.isValid && !current.composing.isCollapsed;

    if (!isComposing && _isSingleNewLineInsertion(
      oldText: oldText,
      newText: newText,
      oldSelection: oldSelection,
      newSelection: current.selection,
    )) {
      _applySelectionChange(engine, oldSelection);
      engine.insertNewLine();
      _syncFromEngine(engine);
      return;
    }

    if (!isComposing && _trySkipClosingCharacter(
      engine: engine,
      oldText: oldText,
      newText: newText,
      oldSelection: oldSelection,
      newSelection: current.selection,
    )) {
      return;
    }

    var prefix = 0;
    final commonLength =
        oldText.length < newText.length ? oldText.length : newText.length;

    while (prefix < commonLength &&
        oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
      prefix++;
    }

    var suffix = 0;
    while (suffix < oldText.length - prefix &&
        suffix < newText.length - prefix &&
        oldText.codeUnitAt(oldText.length - suffix - 1) ==
            newText.codeUnitAt(newText.length - suffix - 1)) {
      suffix++;
    }

    if (_splitsSurrogatePair(oldText, prefix) ||
        _splitsSurrogatePair(newText, prefix)) {
      prefix--;
    }

    final oldSuffixStart = oldText.length - suffix;
    final newSuffixStart = newText.length - suffix;

    if (suffix > 0 &&
        (_splitsSurrogatePair(oldText, oldSuffixStart) ||
            _splitsSurrogatePair(newText, newSuffixStart))) {
      suffix--;
    }

    final removedEnd = oldText.length - suffix;
    final insertedEnd = newText.length - suffix;
    final insertedText = newText.substring(prefix, insertedEnd);

    if (!isComposing && _tryHandleAutoPair(
      engine: engine,
      oldText: oldText,
      newText: newText,
      oldSelection: oldSelection,
      newSelection: current.selection,
      prefix: prefix,
      removedEnd: removedEnd,
      insertedText: insertedText,
    )) {
      return;
    }

    if (oldSelection.isValid &&
        oldSelection.baseOffset >= 0 &&
        oldSelection.extentOffset >= 0 &&
        oldSelection.baseOffset <= oldText.length &&
        oldSelection.extentOffset <= oldText.length) {
      _applySelectionChange(engine, oldSelection);
    }

    final isEnter = !isComposing &&
        insertedText == '\n' &&
        engine.selection.start == prefix &&
        engine.selection.end == removedEnd;

    if (isEnter) {
      engine.insertNewLine();
    } else {
      if (prefix == removedEnd && insertedText.isNotEmpty) {
        engine.selectRange(prefix, prefix);
        engine.insertText(insertedText);
      } else {
        engine.replaceRange(prefix, removedEnd, insertedText);
      }
      _applySelectionChange(engine, current.selection);
    }

    _handleDocumentChanged(engine.document);
  }

  bool _tryHandleAutoPair({
    required EditorController engine,
    required String oldText,
    required String newText,
    required TextSelection oldSelection,
    required TextSelection newSelection,
    required int prefix,
    required int removedEnd,
    required String insertedText,
  }) {
    if (!oldSelection.isValid ||
        !newSelection.isValid ||
        !oldSelection.isCollapsed ||
        !newSelection.isCollapsed ||
        oldSelection.extentOffset < 0 ||
        oldSelection.extentOffset > oldText.length) {
      return false;
    }

    final caret = oldSelection.extentOffset;
    _applySelectionChange(engine, oldSelection);

    // Backspace between an empty pair removes both characters as one edit.
    if (insertedText.isEmpty &&
        removedEnd == caret &&
        prefix == caret - 1 &&
        caret > 0 &&
        caret < oldText.length &&
        newSelection.extentOffset == caret - 1) {
      final opener = oldText.substring(caret - 1, caret);
      final closer = oldText.substring(caret, caret + 1);

      if (_matchingCloser(opener) == closer &&
          newText ==
              oldText.substring(0, caret - 1) +
                  oldText.substring(caret)) {
        engine.replaceRange(caret - 1, caret + 1, '');
        _syncFromEngine(engine);
        return true;
      }
    }

    // Auto-pairing and skipping are limited to a single typed character.
    if (prefix != caret ||
        removedEnd != caret ||
        insertedText.length != 1 ||
        newSelection.extentOffset != caret + 1) {
      return false;
    }

    final typed = insertedText;

    // Typing an existing closing character moves over it instead of duplicating it.
    if (_isClosingCharacter(typed) &&
        caret < oldText.length &&
        oldText.substring(caret, caret + 1) == typed &&
        newText ==
            oldText.substring(0, caret) +
                typed +
                oldText.substring(caret)) {
      engine.selectRange(caret + 1, caret + 1);
      _syncFromEngine(engine);
      return true;
    }

    final closer = _matchingCloser(typed);
    if (closer == null) return false;

    if ((typed == "'" || typed == '"') &&
        !_shouldAutoPairQuote(oldText, caret)) {
      return false;
    }

    engine.insertText('$typed$closer');
    engine.selectRange(caret + 1, caret + 1);
    _syncFromEngine(engine);
    return true;
  }

  bool _trySkipClosingCharacter({
    required EditorController engine,
    required String oldText,
    required String newText,
    required TextSelection oldSelection,
    required TextSelection newSelection,
  }) {
    if (!oldSelection.isValid ||
        !newSelection.isValid ||
        !oldSelection.isCollapsed ||
        !newSelection.isCollapsed) {
      return false;
    }

    final caret = oldSelection.extentOffset;
    if (caret < 0 ||
        caret >= oldText.length ||
        newSelection.extentOffset != caret + 1 ||
        newText.length != oldText.length + 1) {
      return false;
    }

    final character = oldText.substring(caret, caret + 1);
    if (!_isClosingCharacter(character)) return false;

    final expectedText =
        oldText.substring(0, caret) + character + oldText.substring(caret);

    if (newText != expectedText) return false;

    engine.selectRange(caret + 1, caret + 1);
    _syncFromEngine(engine);
    return true;
  }

  String? _matchingCloser(String opener) {
    return switch (opener) {
      '(' => ')',
      '[' => ']',
      '{' => '}',
      "'" => "'",
      '"' => '"',
      _ => null,
    };
  }

  bool _isClosingCharacter(String value) {
    return value == ')' ||
        value == ']' ||
        value == '}' ||
        value == "'" ||
        value == '"';
  }

  bool _shouldAutoPairQuote(String text, int offset) {
    bool isWordCharacter(String value) {
      return RegExp(r'^[\p{L}\p{N}_]$', unicode: true).hasMatch(value);
    }

    if (offset > 0 && isWordCharacter(text.substring(offset - 1, offset))) {
      return false;
    }

    if (offset < text.length &&
        isWordCharacter(text.substring(offset, offset + 1))) {
      return false;
    }

    return true;
  }

  TextRange _validComposingRange(
    TextEditingValue value,
    String text,
  ) {
    final range = value.composing;
    if (!range.isValid ||
        range.start < 0 ||
        range.end < range.start ||
        range.end > text.length) {
      return TextRange.empty;
    }
    return range;
  }

  void _syncFromEngine(EditorController engine) {
    if (_isDetached) return;

    final controller = _textController;
    if (controller == null) return;

    final document = engine.document;
    final selection = engine.selection;
    final length = document.text.length;
    final currentValue = controller.value;
    final composing = currentValue.text == document.text
        ? _validComposingRange(currentValue, document.text)
        : TextRange.empty;

    _isSyncing = true;
    try {
      controller.value = TextEditingValue(
        text: document.text,
        selection: TextSelection(
          baseOffset: selection.baseOffset.clamp(0, length).toInt(),
          extentOffset: selection.extentOffset.clamp(0, length).toInt(),
        ),
        composing: composing,
      );
      _lastValue = controller.value;
    } finally {
      _isSyncing = false;
    }
  }

  bool _isSingleNewLineInsertion({
    required String oldText,
    required String newText,
    required TextSelection oldSelection,
    required TextSelection newSelection,
  }) {
    if (!oldSelection.isValid ||
        !newSelection.isValid ||
        !oldSelection.isCollapsed ||
        !newSelection.isCollapsed) {
      return false;
    }

    final offset = oldSelection.extentOffset;

    if (offset < 0 ||
        offset > oldText.length ||
        newText.length != oldText.length + 1 ||
        newSelection.extentOffset != offset + 1) {
      return false;
    }

    return newText.codeUnitAt(offset) == 0x0A &&
        newText.substring(0, offset) == oldText.substring(0, offset) &&
        newText.substring(offset + 1) == oldText.substring(offset);
  }

  bool _splitsSurrogatePair(String text, int offset) {
    if (offset <= 0 || offset >= text.length) return false;

    final previous = text.codeUnitAt(offset - 1);
    final current = text.codeUnitAt(offset);

    return previous >= 0xD800 &&
        previous <= 0xDBFF &&
        current >= 0xDC00 &&
        current <= 0xDFFF;
  }

  void _applySelectionChange(
    EditorController engine,
    TextSelection selection,
  ) {
    if (!selection.isValid ||
        selection.baseOffset < 0 ||
        selection.extentOffset < 0 ||
        selection.baseOffset > engine.document.text.length ||
        selection.extentOffset > engine.document.text.length) {
      return;
    }

    final text = engine.document.text;
    final baseOffset = _splitsSurrogatePair(text, selection.baseOffset)
        ? selection.baseOffset - 1
        : selection.baseOffset;
    final extentOffset = _splitsSurrogatePair(text, selection.extentOffset)
        ? selection.extentOffset - 1
        : selection.extentOffset;

    engine.selectRange(baseOffset, extentOffset);
  }

  void _handleDocumentChanged(EditorDocument document) {
    if (_isDetached) return;

    final engine = _engine;
    final textController = _textController;

    if (engine == null || textController == null) return;
    if (textController.text == document.text) return;

    final selection = engine.selection;
    final length = document.text.length;

    final base = selection.baseOffset.clamp(0, length).toInt();
    final extent = selection.extentOffset.clamp(0, length).toInt();

    _isSyncing = true;

    try {
      textController.value = TextEditingValue(
        text: document.text,
        selection: TextSelection(
          baseOffset: base,
          extentOffset: extent,
        ),
      );

      _lastValue = textController.value;
    } finally {
      _isSyncing = false;
    }
  }

  void _handleSelectionChanged(EditorSelection selection) {
    if (_isDetached || _isSyncing) return;

    final textController = _textController;
    if (textController == null) return;

    final length = textController.text.length;

    final base = selection.baseOffset.clamp(0, length).toInt();
    final extent = selection.extentOffset.clamp(0, length).toInt();

    final current = textController.value;

    if (current.selection.baseOffset == base &&
        current.selection.extentOffset == extent) {
      return;
    }

    _isSyncing = true;

    try {
      textController.value = current.copyWith(
        selection: TextSelection(
          baseOffset: base,
          extentOffset: extent,
        ),
        composing: _validComposingRange(current, current.text),
      );

      _lastValue = textController.value;
    } finally {
      _isSyncing = false;
    }
  }

  @override
  void updateDiagnostics(List<EditorDiagnostic> diagnostics) {
    final controller = _textController;

    if (controller == null || _isDetached) {
      throw StateError('Editor adapter is not attached.');
    }

    if (controller is! SyntaxTextEditingController) {
      throw StateError(
        'The attached text controller does not support diagnostics.',
      );
    }

    controller.setDiagnostics(diagnostics);
  }

  Future<void> detach() async {
    if (_isDetached) return;

    _isDetached = true;

    final textController = _textController;

    textController?.removeListener(_handleFlutterValueChanged);

    await Future.wait([
      if (_documentSubscription != null)
        _documentSubscription!.cancel(),
      if (_selectionSubscription != null)
        _selectionSubscription!.cancel(),
    ]);

    textController?.dispose();

    _textController = null;
    _documentSubscription = null;
    _selectionSubscription = null;
    _engine = null;
  }
}
