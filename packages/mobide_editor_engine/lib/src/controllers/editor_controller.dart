import 'dart:async';

import '../models/editor_document.dart';
import '../models/editor_selection.dart';

class EditorController {
  EditorController({
    required EditorDocument document,
  })  : _document = document,
        _selection = EditorSelection.collapsed(0);

  EditorDocument _document;
  EditorSelection _selection;

  final StreamController<EditorDocument> _documentChanges =
      StreamController<EditorDocument>.broadcast();

  final StreamController<EditorSelection> _selectionChanges =
      StreamController<EditorSelection>.broadcast();

  bool _isDisposed = false;

  EditorDocument get document => _document;

  EditorSelection get selection => _selection;

  Stream<EditorDocument> get documentChanges =>
      _documentChanges.stream;

  Stream<EditorSelection> get selectionChanges =>
      _selectionChanges.stream;

  bool get isDisposed => _isDisposed;

  void replaceText(String text) {
    _ensureActive();

    _document = _document.copyWith(
      text: text,
      revision: _document.revision + 1,
      updatedAt: DateTime.now(),
    );

    _documentChanges.add(_document);

    if (_selection.end > text.length) {
      setSelection(
        EditorSelection.collapsed(text.length),
      );
    }
  }

  void replaceSelection(String replacement) {
    _ensureActive();

    final currentText = _document.text;
    final start = _selection.start;
    final end = _selection.end;

    final updatedText = currentText.replaceRange(
      start,
      end,
      replacement,
    );

    _document = _document.copyWith(
      text: updatedText,
      revision: _document.revision + 1,
      updatedAt: DateTime.now(),
    );

    _documentChanges.add(_document);

    setSelection(
      EditorSelection.collapsed(start + replacement.length),
    );
  }

  void setSelection(EditorSelection selection) {
    _ensureActive();

    if (selection.baseOffset < 0 ||
        selection.extentOffset < 0 ||
        selection.end > _document.text.length) {
      throw RangeError(
        'Selection offsets must be within document bounds.',
      );
    }

    _selection = selection;
    _selectionChanges.add(_selection);
  }

  void _ensureActive() {
    if (_isDisposed) {
      throw StateError('EditorController has been disposed.');
    }
  }

  Future<void> dispose() async {
    if (_isDisposed) return;

    _isDisposed = true;

    await Future.wait([
      _documentChanges.close(),
      _selectionChanges.close(),
    ]);
  }
}
