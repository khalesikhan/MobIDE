import 'dart:async';

import '../models/editor_document.dart';
import '../models/editor_selection.dart';
import '../models/editor_history_state.dart';

class EditorController {
  EditorController({
    required EditorDocument document,
    this.typingGroupTimeout = const Duration(milliseconds: 500),
  })  : _document = document,
        _selection = EditorSelection.collapsed(0) {
    if (typingGroupTimeout <= Duration.zero) {
      throw ArgumentError.value(
        typingGroupTimeout,
        'typingGroupTimeout',
        'Must be greater than zero.',
      );
    }
  }

  static const int maxHistoryEntries = 100;
  static const int maxHistoryCodeUnits = 2 * 1024 * 1024;

  final Duration typingGroupTimeout;

  EditorDocument _document;
  EditorSelection _selection;

  final List<_EditorSnapshot> _undoHistory = [];
  final List<_EditorSnapshot> _redoHistory = [];

  final StreamController<EditorDocument> _documentChanges =
      StreamController<EditorDocument>.broadcast();

  final StreamController<EditorSelection> _selectionChanges =
      StreamController<EditorSelection>.broadcast();

  final StreamController<EditorHistoryState> _historyChanges =
      StreamController<EditorHistoryState>.broadcast();

  EditorHistoryState? _lastPublishedHistoryState;

  int _undoGroupDepth = 0;
  _EditorSnapshot? _undoGroupSnapshot;

  Timer? _typingGroupTimer;
  _EditorSnapshot? _typingGroupSnapshot;
  int? _typingExpectedOffset;
  int? _preferredColumn;

  bool _isDisposed = false;

  EditorDocument get document => _document;

  EditorSelection get selection => _selection;

  Stream<EditorDocument> get documentChanges =>
      _documentChanges.stream;

  Stream<EditorSelection> get selectionChanges =>
      _selectionChanges.stream;

  Stream<EditorHistoryState> get historyChanges =>
      _historyChanges.stream;

  EditorHistoryState get historyState => EditorHistoryState(
        canUndo: canUndo,
        canRedo: canRedo,
        isUndoGroupOpen: isUndoGroupOpen,
        isTypingGroupOpen: isTypingGroupOpen,
      );

  void _publishHistoryStateIfChanged() {
    if (_isDisposed) return;

    final current = historyState;
    if (current == _lastPublishedHistoryState) return;

    _lastPublishedHistoryState = current;
    _historyChanges.add(current);
  }

  bool get isDisposed => _isDisposed;

  bool get canUndo =>
      !isUndoGroupOpen &&
      (_typingGroupSnapshot != null || _undoHistory.isNotEmpty);

  bool get canRedo =>
      !isUndoGroupOpen &&
      _redoHistory.isNotEmpty;

  bool get isUndoGroupOpen => _undoGroupDepth > 0;

  bool get isTypingGroupOpen => _typingGroupSnapshot != null;

  void beginUndoGroup() {
    _ensureActive();

    _closeTypingGroup();

    _undoGroupDepth++;
    _publishHistoryStateIfChanged();
  }

  void endUndoGroup() {
    _ensureActive();

    if (_undoGroupDepth == 0) {
      throw StateError('No undo group is currently open.');
    }

    _undoGroupDepth--;

    if (_undoGroupDepth == 0) {
      final snapshot = _undoGroupSnapshot;
      _undoGroupSnapshot = null;

      if (snapshot != null) {
        _pushHistory(_undoHistory, snapshot);
      }
    }

    _publishHistoryStateIfChanged();
  }

  /// Inserts text as a typing operation.
  ///
  /// Consecutive insertions are grouped until the timeout expires
  /// or another operation closes the typing group.
  void insertText(String text) {
    _ensureActive();

    if (text.isEmpty) return;

    if (isUndoGroupOpen) {
      replaceSelection(text);
      return;
    }

    final currentText = _document.text;
    final start = _selection.start;
    final end = _selection.end;

    final updatedText = currentText.replaceRange(
      start,
      end,
      text,
    );

    if (updatedText == currentText) return;

    if (_typingGroupSnapshot == null) {
      _redoHistory.clear();
      _typingGroupSnapshot = _createSnapshot();
    } else if (_selectionChangedFromExpectedTypingPosition()) {
      _closeTypingGroup();
      _redoHistory.clear();
      _typingGroupSnapshot = _createSnapshot();
    }

    _applyTextChange(updatedText);

    _selection = EditorSelection.collapsed(
      start + text.length,
    );

    _selectionChanges.add(_selection);
    _typingExpectedOffset = start + text.length;

    _restartTypingGroupTimer();
    _publishHistoryStateIfChanged();
  }

  /// Inserts a line break and preserves the current line indentation.
  ///
  /// The operation replaces the current selection, if any, and is recorded
  /// as one undoable edit.
  void insertNewLine() {
    _ensureActive();

    final text = _document.text;
    final start = _selection.start;
    final end = _selection.end;

    final lineStart = _lineStartOffset(text, start);
    final lineEnd = _lineEndOffset(text, start);

    var indentationEnd = lineStart;

    while (indentationEnd < lineEnd) {
      final codeUnit = text.codeUnitAt(indentationEnd);

      if (codeUnit != 0x20 && codeUnit != 0x09) {
        break;
      }

      indentationEnd++;
    }

    final indentation = text.substring(lineStart, indentationEnd);

    String lineEnding;

    if (lineEnd < text.length) {
      final breakLength = _lineBreakLengthAt(text, lineEnd);
      lineEnding = text.substring(lineEnd, lineEnd + breakLength);
    } else {
      lineEnding = _defaultLineEnding(text);
    }

    replaceRange(start, end, '$lineEnding$indentation');
  }

  String _defaultLineEnding(String text) {
    for (var index = 0; index < text.length; index++) {
      final codeUnit = text.codeUnitAt(index);

      if (codeUnit == 0x0D) {
        if (index + 1 < text.length &&
            text.codeUnitAt(index + 1) == 0x0A) {
          return '\r\n';
        }

        return '\r';
      }

      if (codeUnit == 0x0A) {
        return '\n';
      }
    }

    return '\n';
  }

  /// Replaces the complete document as one independent operation.
  void replaceText(String text) {
    _ensureActive();

    if (text == _document.text) return;

    _closeTypingGroup();

    _recordCurrentState();

    _applyTextChange(text);

    if (_selection.end > text.length) {
      setSelection(
        EditorSelection.collapsed(text.length),
      );
    }
  }

  /// Replaces the current selection as one independent operation.
  ///
  /// Use this for paste, replacement and other non-typing edits.
  void replaceSelection(String replacement) {
    _ensureActive();
    replaceRange(_selection.start, _selection.end, replacement);
  }

  /// Inserts text at a specific UTF-16 code unit offset.
  void insertAt(int offset, String text) {
    _ensureActive();
    _validateTextRange(offset, offset);

    if (text.isEmpty) return;

    replaceRange(offset, offset, text);
  }

  /// Deletes text between [start] and [end].
  void deleteRange(int start, int end) {
    replaceRange(start, end, '');
  }

  /// Replaces text between [start] and [end].
  ///
  /// The resulting selection is collapsed after the inserted text.
  /// The operation participates in an open manual undo group.
  void replaceRange(int start, int end, String replacement) {
    _ensureActive();
    _validateTextRange(start, end);

    final currentText = _document.text;

    if (currentText.substring(start, end) == replacement) {
      return;
    }

    _closeTypingGroup();
    _recordCurrentState();

    final updatedText = currentText.replaceRange(
      start,
      end,
      replacement,
    );

    _applyTextChange(updatedText);

    final nextSelection = EditorSelection.collapsed(
      start + replacement.length,
    );

    if (nextSelection.baseOffset != _selection.baseOffset ||
        nextSelection.extentOffset != _selection.extentOffset) {
      _selection = nextSelection;
      _selectionChanges.add(_selection);
    }
  }



  /// Finds the next occurrence of [query] and selects it.
  ///
  /// Search wraps to the beginning when [wrap] is true.
  /// Returns false when [query] is empty or no match exists.
  bool findNext(
    String query, {
    bool caseSensitive = true,
    bool wrap = true,
  }) {
    _ensureActive();
    if (query.isEmpty) return false;

    final text = _document.text;
    final matches = _searchPattern(
      query,
      caseSensitive: caseSensitive,
    ).allMatches(text);

    if (matches.isEmpty) return false;

    final offset = _selection.isCollapsed
        ? _selection.extentOffset
        : _selection.end;

    RegExpMatch? result;
    for (final match in matches) {
      if (match.start >= offset) {
        result = match;
        break;
      }
    }

    result ??= wrap ? matches.first : null;
    if (result == null) return false;

    selectRange(result.start, result.end);
    return true;
  }

  /// Finds the previous occurrence of [query] and selects it.
  ///
  /// Search wraps to the end when [wrap] is true.
  /// Returns false when [query] is empty or no match exists.
  bool findPrevious(
    String query, {
    bool caseSensitive = true,
    bool wrap = true,
  }) {
    _ensureActive();
    if (query.isEmpty) return false;

    final text = _document.text;
    final matches = _searchPattern(
      query,
      caseSensitive: caseSensitive,
    ).allMatches(text);

    if (matches.isEmpty) return false;

    final offset = _selection.isCollapsed
        ? _selection.extentOffset
        : _selection.start;

    RegExpMatch? result;
    for (final match in matches) {
      if (match.end <= offset) {
        result = match;
      } else {
        break;
      }
    }

    result ??= wrap ? matches.last : null;
    if (result == null) return false;

    selectRange(result.start, result.end);
    return true;
  }

  /// Replaces the currently selected text if it matches [query].
  ///
  /// Returns false when the selection is collapsed or does not match.
  bool replaceCurrent(
    String query,
    String replacement, {
    bool caseSensitive = true,
  }) {
    _ensureActive();
    if (query.isEmpty || _selection.isCollapsed) return false;

    final selectedText = _document.text.substring(
      _selection.start,
      _selection.end,
    );

    final exactPattern = RegExp(
      '^(?:${RegExp.escape(query)})\$',
      caseSensitive: caseSensitive,
      unicode: true,
    );

    if (!exactPattern.hasMatch(selectedText)) return false;

    replaceRange(_selection.start, _selection.end, replacement);
    return true;
  }

  /// Replaces every non-overlapping occurrence of [query].
  ///
  /// All replacements are recorded as one undo operation.
  /// The current selection is adjusted to account for text length changes.
  /// Returns the number of matches replaced.
  int replaceAll(
    String query,
    String replacement, {
    bool caseSensitive = true,
  }) {
    _ensureActive();
    if (query.isEmpty) return 0;

    final currentText = _document.text;
    final matches = _searchPattern(
      query,
      caseSensitive: caseSensitive,
    ).allMatches(currentText).toList();

    if (matches.isEmpty) return 0;

    final oldSelection = _selection;

    int adjustOffset(int offset) {
      var accumulatedDelta = 0;

      for (final match in matches) {
        if (offset < match.start) break;

        if (offset == match.start) {
          return match.start + accumulatedDelta;
        }

        if (offset <= match.end) {
          return match.start +
              accumulatedDelta +
              replacement.length;
        }

        accumulatedDelta += replacement.length -
            (match.end - match.start);
      }

      return offset + accumulatedDelta;
    }

    final updatedText = currentText.replaceAllMapped(
      _searchPattern(query, caseSensitive: caseSensitive),
      (_) => replacement,
    );

    if (updatedText == currentText) return matches.length;

    beginUndoGroup();
    try {
      replaceText(updatedText);

      final adjustedBase = adjustOffset(oldSelection.baseOffset);
      final adjustedExtent = adjustOffset(oldSelection.extentOffset);

      setSelection(
        EditorSelection(
          baseOffset: adjustedBase,
          extentOffset: adjustedExtent,
        ),
      );
    } finally {
      endUndoGroup();
    }

    return matches.length;
  }

  RegExp _searchPattern(
    String query, {
    required bool caseSensitive,
  }) {
    return RegExp(
      RegExp.escape(query),
      caseSensitive: caseSensitive,
      unicode: true,
    );
  }

  /// Returns a copy of the text in the specified range.
  ///
  /// This operation does not modify the document or its selection.
  String copyRange(int start, int end) {
    _ensureActive();
    _validateTextRange(start, end);
    return _document.text.substring(start, end);
  }

  /// Selects text using base and extent offsets.
  ///
  /// Passing the offsets in reverse order creates a reverse selection.
  void selectRange(int baseOffset, int extentOffset) {
    _ensureActive();

    final textLength = _document.text.length;

    if (baseOffset < 0 ||
        extentOffset < 0 ||
        baseOffset > textLength ||
        extentOffset > textLength) {
      throw RangeError(
        'Selection offsets must be within document bounds.',
      );
    }

    setSelection(
      EditorSelection(
        baseOffset: baseOffset,
        extentOffset: extentOffset,
      ),
    );
  }


  /// Selects the word at the given UTF-16 offset.
  ///
  /// Letters, numbers and underscores are treated as word characters.
  /// Punctuation is selected as a single character. Whitespace collapses
  /// the selection at the requested offset.
  void selectWordAt(int offset) {
    _ensureActive();

    final text = _document.text;

    if (offset < 0 || offset > text.length) {
      throw RangeError('Selection offset must be within document bounds.');
    }

    if (_splitsSurrogatePair(text, offset)) {
      throw RangeError('Selection offset must not split a surrogate pair.');
    }

    if (text.isEmpty) {
      setSelection(EditorSelection.collapsed(0));
      return;
    }

    final runes = text.runes.toList();
    final runeOffsets = <int>[];
    var utf16Offset = 0;

    for (final rune in runes) {
      runeOffsets.add(utf16Offset);
      utf16Offset += rune > 0xFFFF ? 2 : 1;
    }

    final targetOffset = offset == text.length ? text.length - 1 : offset;

    var targetIndex = -1;
    for (var index = 0; index < runeOffsets.length; index++) {
      final runeEnd = runeOffsets[index] +
          (runes[index] > 0xFFFF ? 2 : 1);

      if (targetOffset >= runeOffsets[index] &&
          targetOffset < runeEnd) {
        targetIndex = index;
        break;
      }
    }

    if (targetIndex == -1) {
      setSelection(EditorSelection.collapsed(offset));
      return;
    }

    final targetRune = runes[targetIndex];

    if (_isWhitespace(targetRune)) {
      setSelection(EditorSelection.collapsed(offset));
      return;
    }

    final isWord = _isWordRune(targetRune);
    var first = targetIndex;
    var last = targetIndex;

    if (isWord) {
      while (first > 0 && _isWordRune(runes[first - 1])) {
        first--;
      }

      while (last + 1 < runes.length &&
          _isWordRune(runes[last + 1])) {
        last++;
      }
    }

    final start = runeOffsets[first];
    final end = runeOffsets[last] +
        (runes[last] > 0xFFFF ? 2 : 1);

    selectRange(start, end);
  }

  /// Selects the line containing [offset].
  ///
  /// Line-break characters are excluded by default. Set
  /// [includeLineBreak] to true to include LF, CR or CRLF.
  void selectLineAt(
    int offset, {
    bool includeLineBreak = false,
  }) {
    _ensureActive();

    final text = _document.text;

    if (offset < 0 || offset > text.length) {
      throw RangeError('Selection offset must be within document bounds.');
    }

    if (_splitsSurrogatePair(text, offset)) {
      throw RangeError('Selection offset must not split a surrogate pair.');
    }

    // Treat the LF half of CRLF as part of the preceding line.
    var normalizedOffset = offset;
    if (normalizedOffset > 0 &&
        normalizedOffset < text.length &&
        text.codeUnitAt(normalizedOffset) == 0x0A &&
        text.codeUnitAt(normalizedOffset - 1) == 0x0D) {
      normalizedOffset--;
    }

    final start = _lineStartOffset(text, normalizedOffset);
    final lineEnd = _lineEndOffset(text, normalizedOffset);
    final end = includeLineBreak
        ? lineEnd + _lineBreakLengthAt(text, lineEnd)
        : lineEnd;

    selectRange(start, end);
  }

  /// Duplicates the specified range immediately after the original text.
  ///
  /// The duplicate is selected after the operation.
  void duplicateRange(int start, int end) {
    _ensureActive();
    _validateTextRange(start, end);

    if (start == end) return;

    final copiedText = _document.text.substring(start, end);
    insertAt(end, copiedText);

    setSelection(
      EditorSelection(
        baseOffset: end,
        extentOffset: end + copiedText.length,
      ),
    );
  }

  /// Moves a text range to a destination in the original document.
  ///
  /// The destination is measured before the move takes place.
  /// Moving into the selected range is rejected.
  /// The moved text is selected after the operation.
  void moveRange(int start, int end, int destination) {
    _ensureActive();
    _validateTextRange(start, end);

    final currentText = _document.text;
    final textLength = currentText.length;

    if (destination < 0 || destination > textLength) {
      throw RangeError(
        'Destination must be within document bounds.',
      );
    }

    if (_splitsSurrogatePair(currentText, destination)) {
      throw RangeError(
        'Destination must not split a UTF-16 surrogate pair.',
      );
    }

    if (start == end || destination == start || destination == end) {
      return;
    }

    if (destination > start && destination < end) {
      throw ArgumentError(
        'Destination cannot be inside the moved range.',
      );
    }

    final movedText = currentText.substring(start, end);
    final adjustedDestination =
        destination > end ? destination - (end - start) : destination;

    final remainingText = currentText.replaceRange(start, end, '');
    final updatedText = remainingText.replaceRange(
      adjustedDestination,
      adjustedDestination,
      movedText,
    );

    if (updatedText == currentText) return;

    _closeTypingGroup();
    _recordCurrentState();
    _applyTextChange(updatedText);

    _selection = EditorSelection(
      baseOffset: adjustedDestination,
      extentOffset: adjustedDestination + movedText.length,
    );
    _selectionChanges.add(_selection);
  }


  /// Moves the cursor one Unicode code point to the left.
  ///
  /// CRLF line endings are treated as one logical newline.
  /// Adds an indentation unit to every affected line.
  ///
  /// A collapsed selection affects only the current line.
  /// A non-collapsed selection affects every line touched by its range.
  /// The original selection direction is preserved.
  void indentLines({String indent = '  '}) {
    _changeLineIndentation(indent: indent, isIndent: true);
  }

  /// Removes one indentation unit from every affected line.
  ///
  /// A leading tab is removed as one unit. Otherwise, up to
  /// [indent.length] leading spaces are removed.
  void outdentLines({String indent = '  '}) {
    _changeLineIndentation(indent: indent, isIndent: false);
  }

  /// Toggles line comments for every line touched by the current selection.
  ///
  /// The comment prefix is inserted after leading spaces or tabs.
  /// Blank lines are ignored, and the selection direction is preserved.
  /// The complete operation is recorded as one undo step.
  void toggleLineComment({required String prefix}) {
    _ensureActive();

    if (prefix.isEmpty || prefix.contains('\n') || prefix.contains('\r')) {
      throw ArgumentError.value(
        prefix,
        'prefix',
        'Comment prefix must be non-empty and contain no line breaks.',
      );
    }

    final text = _document.text;
    final originalSelection = _selection;
    final firstLineStart = _lineStartOffset(text, originalSelection.start);
    final lastRelevantOffset = originalSelection.isCollapsed
        ? originalSelection.extentOffset
        : originalSelection.end - 1;
    final lastLineStart = _lineStartOffset(text, lastRelevantOffset);

    final lineStarts = <int>[0];
    for (var index = 0; index < text.length; index++) {
      final codeUnit = text.codeUnitAt(index);
      if (codeUnit == 0x0D) {
        if (index + 1 < text.length && text.codeUnitAt(index + 1) == 0x0A) {
          index++;
        }
        lineStarts.add(index + 1);
      } else if (codeUnit == 0x0A) {
        lineStarts.add(index + 1);
      }
    }

    final lines = <({int offset, bool commented})>[];

    for (var lineIndex = 0; lineIndex < lineStarts.length; lineIndex++) {
      final lineStart = lineStarts[lineIndex];
      if (lineStart < firstLineStart || lineStart > lastLineStart) {
        continue;
      }

      var contentEnd = lineIndex + 1 < lineStarts.length
          ? lineStarts[lineIndex + 1]
          : text.length;

      while (contentEnd > lineStart &&
          (text.codeUnitAt(contentEnd - 1) == 0x0A ||
              text.codeUnitAt(contentEnd - 1) == 0x0D)) {
        contentEnd--;
      }

      var commentOffset = lineStart;
      while (commentOffset < contentEnd &&
          (text.codeUnitAt(commentOffset) == 0x20 ||
              text.codeUnitAt(commentOffset) == 0x09)) {
        commentOffset++;
      }

      if (commentOffset == contentEnd) continue;

      lines.add((
        offset: commentOffset,
        commented: text.startsWith(prefix, commentOffset),
      ));
    }

    if (lines.isEmpty) return;

    final shouldUncomment = lines.every((line) => line.commented);
    final edits = <({int start, int removeCount, String insert})>[];

    for (final line in lines) {
      if (shouldUncomment) {
        var removeCount = prefix.length;
        final afterPrefix = line.offset + removeCount;

        if (afterPrefix < text.length &&
            (text.codeUnitAt(afterPrefix) == 0x20 ||
                text.codeUnitAt(afterPrefix) == 0x09)) {
          removeCount++;
        }

        edits.add((
          start: line.offset,
          removeCount: removeCount,
          insert: '',
        ));
      } else if (!line.commented) {
        edits.add((
          start: line.offset,
          removeCount: 0,
          insert: '$prefix ',
        ));
      }
    }

    if (edits.isEmpty) return;

    final buffer = StringBuffer();
    var textOffset = 0;

    for (final edit in edits) {
      buffer.write(text.substring(textOffset, edit.start));
      buffer.write(edit.insert);
      textOffset = edit.start + edit.removeCount;
    }
    buffer.write(text.substring(textOffset));

    final updatedText = buffer.toString();
    if (updatedText == text) return;

    int mapOffset(int offset) {
      var accumulatedDelta = 0;

      for (final edit in edits) {
        if (offset < edit.start) break;

        if (edit.removeCount == 0) {
          accumulatedDelta += edit.insert.length;
          continue;
        }

        if (offset <= edit.start + edit.removeCount) {
          return edit.start + accumulatedDelta;
        }

        accumulatedDelta -= edit.removeCount;
      }

      return offset + accumulatedDelta;
    }

    final nextSelection = EditorSelection(
      baseOffset: mapOffset(originalSelection.baseOffset),
      extentOffset: mapOffset(originalSelection.extentOffset),
    );

    beginUndoGroup();
    try {
      replaceText(updatedText);
      setSelection(nextSelection);
    } finally {
      endUndoGroup();
    }
  }

  void _changeLineIndentation({
    required String indent,
    required bool isIndent,
  }) {
    _ensureActive();

    if (indent.isEmpty || !RegExp(r'^[ \t]+$').hasMatch(indent)) {
      throw ArgumentError.value(
        indent,
        'indent',
        'Indent must contain only spaces or tabs.',
      );
    }

    final text = _document.text;
    final selection = _selection;

    final firstLineStart = _lineStartOffset(text, selection.start);
    final lastRelevantOffset = selection.isCollapsed
        ? selection.extentOffset
        : selection.end - 1;
    final lastLineStart = _lineStartOffset(text, lastRelevantOffset);

    final lineStarts = <int>[0];

    for (var index = 0; index < text.length; index++) {
      final codeUnit = text.codeUnitAt(index);

      if (codeUnit == 0x0D) {
        if (index + 1 < text.length &&
            text.codeUnitAt(index + 1) == 0x0A) {
          index++;
        }
        lineStarts.add(index + 1);
      } else if (codeUnit == 0x0A) {
        lineStarts.add(index + 1);
      }
    }

    final edits = <({int start, int removeCount, String insert})>[];

    for (final lineStart in lineStarts) {
      if (lineStart < firstLineStart || lineStart > lastLineStart) {
        continue;
      }

      if (isIndent) {
        edits.add((
          start: lineStart,
          removeCount: 0,
          insert: indent,
        ));
        continue;
      }

      var removeCount = 0;

      if (lineStart < text.length &&
          text.codeUnitAt(lineStart) == 0x09) {
        removeCount = 1;
      } else {
        while (removeCount < indent.length &&
            lineStart + removeCount < text.length &&
            text.codeUnitAt(lineStart + removeCount) == 0x20) {
          removeCount++;
        }
      }

      if (removeCount > 0) {
        edits.add((
          start: lineStart,
          removeCount: removeCount,
          insert: '',
        ));
      }
    }

    if (edits.isEmpty) return;

    final buffer = StringBuffer();
    var textOffset = 0;

    for (final edit in edits) {
      buffer.write(text.substring(textOffset, edit.start));
      buffer.write(edit.insert);
      textOffset = edit.start + edit.removeCount;
    }

    buffer.write(text.substring(textOffset));
    final updatedText = buffer.toString();

    if (updatedText == text) return;

    int mapOffset(int offset) {
      var accumulatedDelta = 0;

      for (final edit in edits) {
        if (offset < edit.start) break;

        if (edit.removeCount == 0) {
          accumulatedDelta += edit.insert.length;
          continue;
        }

        if (offset == edit.start) continue;

        if (offset < edit.start + edit.removeCount) {
          return edit.start + accumulatedDelta;
        }

        accumulatedDelta -= edit.removeCount;
      }

      return offset + accumulatedDelta;
    }

    final nextSelection = EditorSelection(
      baseOffset: mapOffset(selection.baseOffset),
      extentOffset: mapOffset(selection.extentOffset),
    );

    _closeTypingGroup();
    _recordCurrentState();
    _applyTextChange(updatedText);

    _selection = nextSelection;
    _selectionChanges.add(_selection);
    _preferredColumn = null;
  }

  void moveLeft({bool extendSelection = false}) {
    _ensureActive();
    _preferredColumn = null;

    final text = _document.text;
    final selection = _selection;

    if (!extendSelection && !selection.isCollapsed) {
      _moveCursorTo(selection.start, extendSelection: false);
      return;
    }

    var offset = selection.extentOffset;

    if (offset > 0) {
      if (offset >= 2 &&
          text.codeUnitAt(offset - 2) == 0x0D &&
          text.codeUnitAt(offset - 1) == 0x0A) {
        offset -= 2;
      } else {
        offset--;

        if (offset > 0 &&
            _isLowSurrogate(text.codeUnitAt(offset)) &&
            _isHighSurrogate(text.codeUnitAt(offset - 1))) {
          offset--;
        }
      }
    }

    _moveCursorTo(offset, extendSelection: extendSelection);
  }

  /// Moves the cursor one Unicode code point to the right.
  ///
  /// CRLF line endings are treated as one logical newline.
  void moveRight({bool extendSelection = false}) {
    _ensureActive();
    _preferredColumn = null;

    final text = _document.text;
    final selection = _selection;

    if (!extendSelection && !selection.isCollapsed) {
      _moveCursorTo(selection.end, extendSelection: false);
      return;
    }

    var offset = selection.extentOffset;

    if (offset < text.length) {
      final current = text.codeUnitAt(offset);

      if (current == 0x0D &&
          offset + 1 < text.length &&
          text.codeUnitAt(offset + 1) == 0x0A) {
        offset += 2;
      } else if (_isHighSurrogate(current) &&
          offset + 1 < text.length &&
          _isLowSurrogate(text.codeUnitAt(offset + 1))) {
        offset += 2;
      } else {
        offset++;
      }
    }

    _moveCursorTo(offset, extendSelection: extendSelection);
  }

  /// Moves to the beginning of the previous whitespace-delimited word.
  void moveWordLeft({bool extendSelection = false}) {
    _ensureActive();
    _preferredColumn = null;

    final text = _document.text;
    final selection = _selection;

    if (!extendSelection && !selection.isCollapsed) {
      _moveCursorTo(selection.start, extendSelection: false);
      return;
    }

    var offset = selection.extentOffset;

    while (offset > 0 && _isWhitespace(text.codeUnitAt(offset - 1))) {
      offset--;
    }

    while (offset > 0 && !_isWhitespace(text.codeUnitAt(offset - 1))) {
      offset--;
    }

    _moveCursorTo(offset, extendSelection: extendSelection);
  }

  /// Moves to the end of the next whitespace-delimited word.
  void moveWordRight({bool extendSelection = false}) {
    _ensureActive();
    _preferredColumn = null;

    final text = _document.text;
    final selection = _selection;

    if (!extendSelection && !selection.isCollapsed) {
      _moveCursorTo(selection.end, extendSelection: false);
      return;
    }

    var offset = selection.extentOffset;

    while (offset < text.length &&
        !_isWhitespace(text.codeUnitAt(offset))) {
      offset++;
    }

    while (offset < text.length &&
        _isWhitespace(text.codeUnitAt(offset))) {
      offset++;
    }

    _moveCursorTo(offset, extendSelection: extendSelection);
  }

  /// Moves to the beginning of the current line.
  void moveToLineStart({bool extendSelection = false}) {
    _ensureActive();
    _preferredColumn = null;

    final lineStart = _lineStartOffset(
      _document.text,
      _selection.extentOffset,
    );

    _moveCursorTo(lineStart, extendSelection: extendSelection);
  }

  /// Moves to the end of the current line, excluding its line ending.
  void moveToLineEnd({bool extendSelection = false}) {
    _ensureActive();
    _preferredColumn = null;

    final lineEnd = _lineEndOffset(
      _document.text,
      _selection.extentOffset,
    );

    _moveCursorTo(lineEnd, extendSelection: extendSelection);
  }

  /// Moves to the previous line while preserving the preferred column.
  void moveUp({bool extendSelection = false}) {
    _ensureActive();

    final text = _document.text;
    final offset = _selection.extentOffset;
    final lineStart = _lineStartOffset(text, offset);

    _preferredColumn ??= offset - lineStart;

    if (lineStart == 0) return;

    var previousLineEnd = lineStart - 1;

    if (text.codeUnitAt(previousLineEnd) == 0x0A &&
        previousLineEnd > 0 &&
        text.codeUnitAt(previousLineEnd - 1) == 0x0D) {
      previousLineEnd--;
    }

    final previousLineStart = _lineStartOffset(
      text,
      previousLineEnd,
    );
    final previousLineLength = previousLineEnd - previousLineStart;

    final target = previousLineStart +
        (_preferredColumn! < previousLineLength
            ? _preferredColumn!
            : previousLineLength);

    final preferredColumn = _preferredColumn!;
    _moveCursorTo(target, extendSelection: extendSelection);
    _preferredColumn = preferredColumn;
  }

  /// Moves to the next line while preserving the preferred column.
  void moveDown({bool extendSelection = false}) {
    _ensureActive();

    final text = _document.text;
    final offset = _selection.extentOffset;
    final lineStart = _lineStartOffset(text, offset);
    final lineEnd = _lineEndOffset(text, offset);

    if (lineEnd == text.length) return;

    _preferredColumn ??= offset - lineStart;

    final nextLineStart =
        lineEnd + _lineBreakLengthAt(text, lineEnd);
    final nextLineEnd = _lineEndOffset(text, nextLineStart);
    final nextLineLength = nextLineEnd - nextLineStart;

    final target = nextLineStart +
        (_preferredColumn! < nextLineLength
            ? _preferredColumn!
            : nextLineLength);

    final preferredColumn = _preferredColumn!;
    _moveCursorTo(target, extendSelection: extendSelection);
    _preferredColumn = preferredColumn;
  }

  void _moveCursorTo(
    int offset, {
    required bool extendSelection,
  }) {
    final nextSelection = extendSelection
        ? EditorSelection(
            baseOffset: _selection.baseOffset,
            extentOffset: offset,
          )
        : EditorSelection.collapsed(offset);

    setSelection(nextSelection);
  }

  int _lineStartOffset(String text, int offset) {
    for (var index = offset - 1; index >= 0; index--) {
      final codeUnit = text.codeUnitAt(index);

      if (codeUnit == 0x0A || codeUnit == 0x0D) {
        return index + 1;
      }
    }

    return 0;
  }

  int _lineEndOffset(String text, int offset) {
    for (var index = offset; index < text.length; index++) {
      final codeUnit = text.codeUnitAt(index);

      if (codeUnit == 0x0A || codeUnit == 0x0D) {
        return index;
      }
    }

    return text.length;
  }

  int _lineBreakLengthAt(String text, int offset) {
    if (offset < 0 || offset >= text.length) {
      return 0;
    }

    if (text.codeUnitAt(offset) == 0x0D &&
        offset + 1 < text.length &&
        text.codeUnitAt(offset + 1) == 0x0A) {
      return 2;
    }

    return 1;
  }

  static final RegExp _whitespacePattern = RegExp(r'^\s$');

  static final RegExp _wordCharacterPattern = RegExp(
    r'^[\p{L}\p{N}_]$',
    unicode: true,
  );

  bool _isWordRune(int rune) {
    return _wordCharacterPattern.hasMatch(String.fromCharCode(rune));
  }


  bool _isWhitespace(int codeUnit) {
    return _whitespacePattern.hasMatch(
      String.fromCharCode(codeUnit),
    );
  }

  bool _isHighSurrogate(int codeUnit) {
    return codeUnit >= 0xD800 && codeUnit <= 0xDBFF;
  }

  bool _isLowSurrogate(int codeUnit) {
    return codeUnit >= 0xDC00 && codeUnit <= 0xDFFF;
  }

  bool _splitsSurrogatePair(String text, int offset) {
    if (offset <= 0 || offset >= text.length) return false;

    return _isHighSurrogate(text.codeUnitAt(offset - 1)) &&
        _isLowSurrogate(text.codeUnitAt(offset));
  }

  void _validateTextRange(int start, int end) {
    final text = _document.text;
    final textLength = text.length;

    if (start < 0 ||
        end < start ||
        end > textLength) {
      throw RangeError(
        'Text range must satisfy 0 <= start <= end <= document length.',
      );
    }

    if (_splitsSurrogatePair(text, start) ||
        _splitsSurrogatePair(text, end)) {
      throw RangeError(
        'Text range boundaries must not split a UTF-16 surrogate pair.',
      );
    }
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

    if (_splitsSurrogatePair(_document.text, selection.baseOffset) ||
        _splitsSurrogatePair(_document.text, selection.extentOffset)) {
      throw RangeError(
        'Selection offsets must not split a UTF-16 surrogate pair.',
      );
    }

    final changed =
        selection.baseOffset != _selection.baseOffset ||
        selection.extentOffset != _selection.extentOffset;

    if (!changed) return;

    _closeTypingGroup();
    _preferredColumn = null;

    _selection = selection;
    _selectionChanges.add(_selection);
  }

  void undo() {
    _ensureActive();
    _ensureUndoGroupClosed();

    _closeTypingGroup();

    if (!canUndo) return;

    final previous = _undoHistory.removeLast();

    _pushHistory(
      _redoHistory,
      _createSnapshot(),
    );

    _restoreSnapshot(previous);
  }

  void redo() {
    _ensureActive();
    _ensureUndoGroupClosed();

    _closeTypingGroup();

    if (!canRedo) return;

    final next = _redoHistory.removeLast();

    _pushHistory(
      _undoHistory,
      _createSnapshot(),
    );

    _restoreSnapshot(next);
  }

  bool _selectionChangedFromExpectedTypingPosition() {
    final expectedOffset = _typingExpectedOffset;

    return expectedOffset == null ||
        !_selection.isCollapsed ||
        _selection.extentOffset != expectedOffset;
  }

  void _restartTypingGroupTimer() {
    _typingGroupTimer?.cancel();

    _typingGroupTimer = Timer(
      typingGroupTimeout,
      () {
        if (!_isDisposed) {
          _closeTypingGroup();
        }
      },
    );
  }

  void _closeTypingGroup() {
    _typingGroupTimer?.cancel();
    _typingGroupTimer = null;

    final snapshot = _typingGroupSnapshot;
    _typingGroupSnapshot = null;
    _typingExpectedOffset = null;

    if (snapshot != null) {
      _pushHistory(_undoHistory, snapshot);
      _publishHistoryStateIfChanged();
    }
  }

  void _recordCurrentState() {
    if (_undoGroupDepth > 0) {
      if (_undoGroupSnapshot == null) {
        _redoHistory.clear();
        _undoGroupSnapshot = _createSnapshot();
      }

      _publishHistoryStateIfChanged();
      return;
    }

    _redoHistory.clear();

    _pushHistory(
      _undoHistory,
      _createSnapshot(),
    );

    _publishHistoryStateIfChanged();
  }

  void _applyTextChange(String text) {
    _document = _document.copyWith(
      text: text,
      revision: _document.revision + 1,
      updatedAt: DateTime.now(),
    );

    _documentChanges.add(_document);
  }

  _EditorSnapshot _createSnapshot() {
    return _EditorSnapshot(
      text: _document.text,
      selection: _selection,
    );
  }

  void _pushHistory(
    List<_EditorSnapshot> history,
    _EditorSnapshot snapshot,
  ) {
    history.add(snapshot);
    _trimHistory();
  }

  void _trimHistory() {
    var totalCodeUnits = 0;

    for (final snapshot in _undoHistory) {
      totalCodeUnits += snapshot.text.length;
    }

    for (final snapshot in _redoHistory) {
      totalCodeUnits += snapshot.text.length;
    }

    while (_undoHistory.length + _redoHistory.length >
            maxHistoryEntries ||
        totalCodeUnits > maxHistoryCodeUnits) {
      final List<_EditorSnapshot> target;

      if (_undoHistory.isNotEmpty) {
        target = _undoHistory;
      } else if (_redoHistory.isNotEmpty) {
        target = _redoHistory;
      } else {
        break;
      }

      final removed = target.removeAt(0);
      totalCodeUnits -= removed.text.length;
    }
  }

  void _restoreSnapshot(_EditorSnapshot snapshot) {
    _document = _document.copyWith(
      text: snapshot.text,
      revision: _document.revision + 1,
      updatedAt: DateTime.now(),
    );

    _documentChanges.add(_document);

    _selection = snapshot.selection;
    _selectionChanges.add(_selection);

    _publishHistoryStateIfChanged();
  }

  void _ensureUndoGroupClosed() {
    if (isUndoGroupOpen) {
      throw StateError(
        'Undo and redo are unavailable while an undo group is open.',
      );
    }
  }

  void _ensureActive() {
    if (_isDisposed) {
      throw StateError('EditorController has been disposed.');
    }
  }

  Future<void> dispose() async {
    if (_isDisposed) return;

    _isDisposed = true;

    _typingGroupTimer?.cancel();
    _typingGroupTimer = null;

    _typingGroupSnapshot = null;
    _typingExpectedOffset = null;
    _undoGroupDepth = 0;
    _undoGroupSnapshot = null;

    _undoHistory.clear();
    _redoHistory.clear();

    await Future.wait([
      _documentChanges.close(),
      _selectionChanges.close(),
      _historyChanges.close(),
    ]);
  }
}

class _EditorSnapshot {
  const _EditorSnapshot({
    required this.text,
    required this.selection,
  });

  final String text;
  final EditorSelection selection;
}
