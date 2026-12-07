import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'editor_engine_adapter.dart';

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
    _textController = TextEditingController(
      text: controller.document.text,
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
    } else {
      _applySelectionChange(engine, currentValue.selection);
    }

    _lastValue = textController.value;
  }

  void _applyTextChange(
    EditorController engine,
    TextEditingValue previous,
    TextEditingValue current,
  ) {
    final oldText = previous.text;
    final newText = current.text;
    final oldSelection = previous.selection;

    // Detect Enter using caret positions. A common-prefix diff alone
    // can mistake an existing line break for the newly inserted one.
    if (_isSingleNewLineInsertion(
      oldText: oldText,
      newText: newText,
      oldSelection: oldSelection,
      newSelection: current.selection,
    )) {
      _applySelectionChange(engine, oldSelection);
      engine.insertNewLine();
      _handleDocumentChanged(engine.document);
      return;
    }

    var prefix = 0;
    final commonLength = oldText.length < newText.length
        ? oldText.length
        : newText.length;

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

    // Keep replacement boundaries outside UTF-16 surrogate pairs.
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

    if (oldSelection.isValid &&
        oldSelection.baseOffset >= 0 &&
        oldSelection.extentOffset >= 0 &&
        oldSelection.baseOffset <= oldText.length &&
        oldSelection.extentOffset <= oldText.length) {
      _applySelectionChange(engine, oldSelection);
    }

    final isEnter = insertedText == '\n' &&
        engine.selection.start == prefix &&
        engine.selection.end == removedEnd;

    if (isEnter) {
      // The engine calculates the correct caret position after
      // inserting the inherited indentation. Do not overwrite it
      // with Flutter's pre-indentation selection.
      engine.insertNewLine();
    } else {
      if (prefix == removedEnd && insertedText.isNotEmpty) {
        engine.insertText(insertedText);
      } else {
        engine.replaceRange(prefix, removedEnd, insertedText);
      }

      _applySelectionChange(engine, current.selection);
    }

    // Synchronize immediately instead of waiting for the asynchronous
    // documentChanges stream event.
    _handleDocumentChanged(engine.document);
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
        composing: TextRange.empty,
      );

      _lastValue = textController.value;
    } finally {
      _isSyncing = false;
    }
  }

  @override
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
