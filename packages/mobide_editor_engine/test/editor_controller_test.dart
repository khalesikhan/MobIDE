import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:test/test.dart';

void main() {
  group('EditorController', () {
    late EditorController controller;

    setUp(() {
      controller = EditorController(
        document: const EditorDocument(
          id: 'test-document',
          text: 'Hello world',
        ),
      );
    });

    tearDown(() async {
      await controller.dispose();
    });

    test('moves cursor left and right', () {
      controller.setSelection(EditorSelection.collapsed(5));

      controller.moveLeft();
      expect(controller.selection.extentOffset, 4);

      controller.moveRight();
      expect(controller.selection.extentOffset, 5);
    });

    test('does not move beyond document boundaries', () {
      controller.moveLeft();
      expect(controller.selection.extentOffset, 0);

      controller.setSelection(EditorSelection.collapsed(11));
      controller.moveRight();
      expect(controller.selection.extentOffset, 11);
    });

    test('moves over a Unicode surrogate pair safely', () {
      controller.replaceText('A😀B');

      controller.setSelection(EditorSelection.collapsed(3));
      controller.moveLeft();
      expect(controller.selection.extentOffset, 1);

      controller.moveRight();
      expect(controller.selection.extentOffset, 3);
    });

    test('collapses a selection when moving left or right', () {
      controller.selectRange(2, 8);

      controller.moveLeft();
      expect(controller.selection.isCollapsed, isTrue);
      expect(controller.selection.extentOffset, 2);

      controller.selectRange(2, 8);
      controller.moveRight();
      expect(controller.selection.isCollapsed, isTrue);
      expect(controller.selection.extentOffset, 8);
    });

    test('extends selection while moving', () {
      controller.setSelection(EditorSelection.collapsed(2));

      controller.moveRight(extendSelection: true);
      expect(controller.selection.baseOffset, 2);
      expect(controller.selection.extentOffset, 3);

      controller.moveRight(extendSelection: true);
      expect(controller.selection.baseOffset, 2);
      expect(controller.selection.extentOffset, 4);
    });

    test('moves by whitespace-delimited words', () {
      controller.replaceText('Hello world again');
      controller.setSelection(EditorSelection.collapsed(11));

      controller.moveWordLeft();
      expect(controller.selection.extentOffset, 6);

      controller.moveWordRight();
      expect(controller.selection.extentOffset, 12);
    });

    test('moves to line start and line end', () {
      controller.replaceText('first line\nsecond line');
      controller.setSelection(EditorSelection.collapsed(16));

      controller.moveToLineStart();
      expect(controller.selection.extentOffset, 11);

      controller.moveToLineEnd();
      expect(controller.selection.extentOffset, 22);
    });

    test('handles Windows CRLF line endings', () {
      controller.replaceText('ab\r\ncd');
      controller.setSelection(EditorSelection.collapsed(5));

      controller.moveToLineStart();
      expect(controller.selection.extentOffset, 4);

      controller.moveToLineEnd();
      expect(controller.selection.extentOffset, 6);
    });

    test('moves across CRLF as one logical newline', () {
      controller.replaceText('a\r\nb');
      controller.setSelection(EditorSelection.collapsed(3));

      controller.moveLeft();
      expect(controller.selection.extentOffset, 1);

      controller.moveRight();
      expect(controller.selection.extentOffset, 3);
    });

    test('handles legacy CR line endings', () {
      controller.replaceText('ab\rcd');
      controller.setSelection(EditorSelection.collapsed(4));

      controller.moveToLineStart();
      expect(controller.selection.extentOffset, 3);

      controller.moveToLineEnd();
      expect(controller.selection.extentOffset, 5);
    });

    test('moves vertically with CRLF line endings', () {
      controller.replaceText('abc\r\nxy\r\nabcdef');
      controller.setSelection(EditorSelection.collapsed(2));

      controller.moveDown();
      expect(controller.selection.extentOffset, 7);

      controller.moveDown();
      expect(controller.selection.extentOffset, 11);
    });

    test('moves vertically with CR line endings', () {
      controller.replaceText('abc\rxy\rabcdef');
      controller.setSelection(EditorSelection.collapsed(2));

      controller.moveDown();
      expect(controller.selection.extentOffset, 6);

      controller.moveDown();
      expect(controller.selection.extentOffset, 9);
    });

    test('recognizes Unicode whitespace between words', () {
      controller.replaceText('one\u00A0two\u2003three');
      controller.setSelection(EditorSelection.collapsed(8));

      controller.moveWordLeft();
      expect(controller.selection.extentOffset, 4);

      controller.moveWordRight();
      expect(controller.selection.extentOffset, 8);
    });

    test('moves vertically between lines', () {
      controller.replaceText('abcd\nxy\nabcdef');
      controller.setSelection(EditorSelection.collapsed(3));

      controller.moveDown();
      expect(controller.selection.extentOffset, 7);

      controller.moveDown();
      expect(controller.selection.extentOffset, 11);
    });

    test('preserves preferred column across short lines', () {
      controller.replaceText('abcdef\nxy\nabcdef');
      controller.setSelection(EditorSelection.collapsed(5));

      controller.moveDown();
      expect(controller.selection.extentOffset, 9);

      controller.moveDown();
      expect(controller.selection.extentOffset, 15);
    });

    test('moves upward and preserves preferred column', () {
      controller.replaceText('abcde\nxy\nabcdef');
      controller.setSelection(EditorSelection.collapsed(12));

      controller.moveUp();
      expect(controller.selection.extentOffset, 8);

      controller.moveUp();
      expect(controller.selection.extentOffset, 3);
    });

    test('does not move vertically beyond document boundaries', () {
      controller.replaceText('abc\ndef');
      controller.setSelection(EditorSelection.collapsed(1));

      controller.moveUp();
      expect(controller.selection.extentOffset, 1);

      controller.setSelection(EditorSelection.collapsed(6));
      controller.moveDown();
      expect(controller.selection.extentOffset, 6);
    });

    test('preserves preferred column when moving down and back up', () {
      controller.replaceText('abcdef\nxy\nabcdef');
      controller.setSelection(EditorSelection.collapsed(5));

      controller.moveDown();
      expect(controller.selection.extentOffset, 9);

      controller.moveUp();
      expect(controller.selection.extentOffset, 5);
    });

    test('vertical movement can extend selection', () {
      controller.replaceText('abc\ndef');
      controller.setSelection(EditorSelection.collapsed(1));

      controller.moveDown(extendSelection: true);

      expect(controller.selection.baseOffset, 1);
      expect(controller.selection.extentOffset, 5);
    });

    test('cursor navigation does not create undo history', () {
      controller.setSelection(EditorSelection.collapsed(5));

      controller.moveLeft();
      controller.moveRight();
      controller.moveWordLeft();

      expect(controller.document.text, 'Hello world');
      expect(controller.document.revision, 0);
      expect(controller.canUndo, isFalse);
    });

    test('creates a document with its initial text', () {
      expect(controller.document.id, 'test-document');
      expect(controller.document.text, 'Hello world');
      expect(controller.document.revision, 0);
    });

    test('replaces the full text and increments revision', () {
      controller.replaceText('MobIDE');

      expect(controller.document.text, 'MobIDE');
      expect(controller.document.revision, 1);
      expect(controller.document.updatedAt, isNotNull);
    });

    test('replaces selected text correctly', () {
      controller.setSelection(
        const EditorSelection(
          baseOffset: 6,
          extentOffset: 11,
        ),
      );

      controller.replaceSelection('MobIDE');

      expect(controller.document.text, 'Hello MobIDE');
      expect(controller.document.revision, 1);
      expect(controller.selection.isCollapsed, isTrue);
      expect(controller.selection.extentOffset, 12);
    });

    test('publishes document changes through its stream', () async {
      final expectation = expectLater(
        controller.documentChanges,
        emits(
          isA<EditorDocument>().having(
            (document) => document.text,
            'text',
            'Updated text',
          ),
        ),
      );

      controller.replaceText('Updated text');

      await expectation;
    });

    test('rejects selections outside the document', () {
      expect(
        () => controller.setSelection(
          const EditorSelection(
            baseOffset: 0,
            extentOffset: 100,
          ),
        ),
        throwsRangeError,
      );
    });

    test('rejects negative selection offsets', () {
      expect(
        () => controller.setSelection(
          const EditorSelection(
            baseOffset: -1,
            extentOffset: 0,
          ),
        ),
        throwsRangeError,
      );
    });

    test('undo restores the previous document', () {
      controller.replaceText('MobIDE');

      expect(controller.canUndo, isTrue);

      controller.undo();

      expect(controller.document.text, 'Hello world');
      expect(controller.document.revision, 2);
      expect(controller.canUndo, isFalse);
      expect(controller.canRedo, isTrue);
    });

    test('redo restores the changed document', () {
      controller.replaceText('MobIDE');
      controller.undo();
      controller.redo();

      expect(controller.document.text, 'MobIDE');
      expect(controller.document.revision, 3);
      expect(controller.canRedo, isFalse);
    });

    test('new edits clear redo history', () {
      controller.replaceText('First');
      controller.undo();

      expect(controller.canRedo, isTrue);

      controller.replaceText('Second');

      expect(controller.document.text, 'Second');
      expect(controller.canRedo, isFalse);
    });

    test('undo restores the previous selection', () {
      controller.setSelection(
        const EditorSelection(
          baseOffset: 6,
          extentOffset: 11,
        ),
      );

      controller.replaceSelection('MobIDE');
      controller.undo();

      expect(controller.document.text, 'Hello world');
      expect(controller.selection.baseOffset, 6);
      expect(controller.selection.extentOffset, 11);
    });

    test('history is limited to the configured entry count', () {
      for (var i = 0; i < EditorController.maxHistoryEntries + 10; i++) {
        controller.replaceText('Text $i');
      }

      var undoCount = 0;

      while (controller.canUndo) {
        controller.undo();
        undoCount++;
      }

      expect(
        undoCount,
        EditorController.maxHistoryEntries,
      );
    });

    test('groups multiple edits into one undo operation', () {
      controller.beginUndoGroup();
      controller.replaceText('First');
      controller.replaceText('Second');
      controller.replaceText('Third');

      expect(controller.isUndoGroupOpen, isTrue);
      expect(controller.canUndo, isFalse);

      controller.endUndoGroup();

      expect(controller.isUndoGroupOpen, isFalse);
      expect(controller.canUndo, isTrue);
      expect(controller.document.text, 'Third');

      controller.undo();

      expect(controller.document.text, 'Hello world');
      expect(controller.canUndo, isFalse);
      expect(controller.canRedo, isTrue);
    });

    test('redo restores all grouped edits', () {
      controller.beginUndoGroup();
      controller.replaceText('First');
      controller.replaceText('Second');
      controller.endUndoGroup();

      controller.undo();
      controller.redo();

      expect(controller.document.text, 'Second');
      expect(controller.canRedo, isFalse);
    });

    test('nested groups create only one history entry', () {
      controller.beginUndoGroup();
      controller.replaceText('First');

      controller.beginUndoGroup();
      controller.replaceText('Second');
      controller.endUndoGroup();

      controller.replaceText('Third');

      expect(controller.isUndoGroupOpen, isTrue);

      controller.endUndoGroup();
      controller.undo();

      expect(controller.document.text, 'Hello world');
      expect(controller.canUndo, isFalse);
    });

    test('empty groups do not create history entries', () {
      controller.beginUndoGroup();
      controller.endUndoGroup();

      expect(controller.canUndo, isFalse);
      expect(controller.canRedo, isFalse);
    });

    test('undo availability is disabled while a group is open', () {
      controller.replaceText('First');
      controller.replaceText('Second');

      expect(controller.canUndo, isTrue);

      controller.beginUndoGroup();

      expect(controller.canUndo, isFalse);

      controller.replaceText('Third');
      controller.endUndoGroup();

      expect(controller.canUndo, isTrue);
      expect(controller.document.text, 'Third');
    });

    test('redo availability is disabled while a group is open', () {
      controller.replaceText('First');
      controller.undo();

      expect(controller.canRedo, isTrue);

      controller.beginUndoGroup();

      expect(controller.canRedo, isFalse);

      controller.replaceText('Second');
      controller.endUndoGroup();

      expect(controller.canRedo, isFalse);
    });

    test('ending a group without beginning it throws', () {
      expect(
        controller.endUndoGroup,
        throwsStateError,
      );
    });

    test('undo and redo are rejected while a group is open', () {
      controller.beginUndoGroup();
      controller.replaceText('Changed');

      expect(controller.undo, throwsStateError);
      expect(controller.redo, throwsStateError);

      controller.endUndoGroup();
    });

    test('consecutive typing operations are grouped into one undo', () {
      controller.setSelection(
        EditorSelection.collapsed(controller.document.text.length),
      );

      controller.insertText('!');
      controller.insertText('?');

      expect(controller.document.text, 'Hello world!?');
      expect(controller.isTypingGroupOpen, isTrue);
      expect(controller.canUndo, isTrue);

      controller.undo();

      expect(controller.document.text, 'Hello world');
      expect(controller.isTypingGroupOpen, isFalse);
    });

    test('typing group closes after the configured timeout', () async {
      final timedController = EditorController(
        document: const EditorDocument(
          id: 'timeout-test',
          text: 'Hello',
        ),
        typingGroupTimeout: const Duration(milliseconds: 30),
      );

      try {
        timedController.setSelection(
          EditorSelection.collapsed(
            timedController.document.text.length,
          ),
        );

        timedController.insertText('!');

        expect(timedController.isTypingGroupOpen, isTrue);

        await Future<void>.delayed(
          const Duration(milliseconds: 80),
        );

        expect(timedController.isTypingGroupOpen, isFalse);
        expect(timedController.canUndo, isTrue);

        timedController.undo();

        expect(timedController.document.text, 'Hello');
      } finally {
        await timedController.dispose();
      }
    });

    test('moving the cursor separates typing groups', () {
      controller.setSelection(
        EditorSelection.collapsed(controller.document.text.length),
      );

      controller.insertText('A');

      expect(controller.isTypingGroupOpen, isTrue);

      controller.setSelection(
        EditorSelection.collapsed(0),
      );

      expect(controller.isTypingGroupOpen, isFalse);

      controller.insertText('B');

      expect(controller.document.text, 'BHello worldA');

      controller.undo();

      expect(controller.document.text, 'Hello worldA');

      controller.undo();

      expect(controller.document.text, 'Hello world');
    });

    test('paste creates an independent undo operation', () {
      controller.setSelection(
        const EditorSelection(
          baseOffset: 6,
          extentOffset: 11,
        ),
      );

      controller.replaceSelection('MobIDE');

      expect(controller.document.text, 'Hello MobIDE');
      expect(controller.isTypingGroupOpen, isFalse);

      controller.undo();

      expect(controller.document.text, 'Hello world');
    });

    test('typing timer is safely cancelled during disposal', () async {
      final timedController = EditorController(
        document: const EditorDocument(
          id: 'dispose-test',
          text: 'Hello',
        ),
        typingGroupTimeout: const Duration(milliseconds: 30),
      );

      timedController.setSelection(
        EditorSelection.collapsed(
          timedController.document.text.length,
        ),
      );

      timedController.insertText('!');

      expect(timedController.isTypingGroupOpen, isTrue);

      await timedController.dispose();

      await Future<void>.delayed(
        const Duration(milliseconds: 80),
      );

      expect(timedController.isDisposed, isTrue);
      expect(timedController.isTypingGroupOpen, isFalse);
    });

    test('rejects a zero or negative typing timeout', () {
      expect(
        () => EditorController(
          document: const EditorDocument(
            id: 'invalid-timeout',
            text: '',
          ),
          typingGroupTimeout: Duration.zero,
        ),
        throwsArgumentError,
      );

      expect(
        () => EditorController(
          document: const EditorDocument(
            id: 'negative-timeout',
            text: '',
          ),
          typingGroupTimeout: const Duration(milliseconds: -1),
        ),
        throwsArgumentError,
      );
    });

    test('does not allow operations after disposal', () async {
      await controller.dispose();

      expect(controller.isDisposed, isTrue);

      expect(
        () => controller.replaceText('Invalid'),
        throwsStateError,
      );

      expect(controller.undo, throwsStateError);
      expect(controller.redo, throwsStateError);
      expect(controller.beginUndoGroup, throwsStateError);
      expect(controller.endUndoGroup, throwsStateError);

      await controller.dispose();
    });

    test('inserts text at an exact offset', () {
      controller.insertAt(5, '!');

      expect(controller.document.text, 'Hello! world');
      expect(controller.selection.extentOffset, 6);
      expect(controller.document.revision, 1);
      expect(controller.canUndo, isTrue);
    });

    test('deletes text in the specified range', () {
      controller.deleteRange(5, 11);

      expect(controller.document.text, 'Hello');
      expect(controller.selection.extentOffset, 5);
      expect(controller.document.revision, 1);
    });

    test('replaces text in the specified range', () {
      controller.replaceRange(6, 11, 'MobIDE');

      expect(controller.document.text, 'Hello MobIDE');
      expect(controller.selection.isCollapsed, isTrue);
      expect(controller.selection.extentOffset, 12);
      expect(controller.document.revision, 1);
    });

    test('insert operation supports multiline text', () {
      controller.insertAt(5, '\nMobIDE');

      expect(controller.document.text, 'Hello\nMobIDE world');
      expect(controller.selection.extentOffset, 12);
    });

    test('undo and redo work with range operations', () {
      controller.insertAt(5, '!');

      expect(controller.document.text, 'Hello! world');

      controller.undo();

      expect(controller.document.text, 'Hello world');

      controller.redo();

      expect(controller.document.text, 'Hello! world');
    });

    test('range operations inside a manual group create one undo entry', () {
      controller.beginUndoGroup();

      controller.insertAt(5, ' MobIDE');
      controller.replaceRange(0, 5, 'Welcome');

      controller.endUndoGroup();

      expect(controller.document.text, 'Welcome MobIDE world');
      expect(controller.canUndo, isTrue);

      controller.undo();

      expect(controller.document.text, 'Hello world');
      expect(controller.canUndo, isFalse);
    });

    test('rejects invalid text ranges without changing the document', () {
      expect(
        () => controller.insertAt(-1, 'X'),
        throwsRangeError,
      );

      expect(
        () => controller.deleteRange(5, 4),
        throwsRangeError,
      );

      expect(
        () => controller.replaceRange(0, 100, 'X'),
        throwsRangeError,
      );

      expect(controller.document.text, 'Hello world');
      expect(controller.document.revision, 0);
      expect(controller.canUndo, isFalse);
    });

    test('range edits clear the redo history', () {
      controller.replaceText('First');
      controller.undo();

      expect(controller.canRedo, isTrue);

      controller.insertAt(0, 'New ');

      expect(controller.document.text, 'New Hello world');
      expect(controller.canRedo, isFalse);
    });

    test('empty insertion does not create an undo entry', () {
      controller.insertAt(5, '');

      expect(controller.document.text, 'Hello world');
      expect(controller.document.revision, 0);
      expect(controller.canUndo, isFalse);
    });

    test('replacing a range with identical text does not create history', () {
      controller.replaceRange(0, 5, 'Hello');

      expect(controller.document.text, 'Hello world');
      expect(controller.document.revision, 0);
      expect(controller.canUndo, isFalse);
    });

    test('copies a range without modifying the document', () {
      final copied = controller.copyRange(6, 11);

      expect(copied, 'world');
      expect(controller.document.text, 'Hello world');
      expect(controller.document.revision, 0);
      expect(controller.canUndo, isFalse);
    });

    test('selects a range with forward offsets', () {
      controller.selectRange(0, 5);

      expect(controller.selection.baseOffset, 0);
      expect(controller.selection.extentOffset, 5);
      expect(controller.selection.start, 0);
      expect(controller.selection.end, 5);
    });

    test('supports reverse text selection', () {
      controller.selectRange(5, 0);

      expect(controller.selection.baseOffset, 5);
      expect(controller.selection.extentOffset, 0);
      expect(controller.selection.start, 0);
      expect(controller.selection.end, 5);
      expect(controller.selection.isCollapsed, isFalse);
    });

    test('duplicates a range and supports undo and redo', () {
      controller.duplicateRange(6, 11);

      expect(controller.document.text, 'Hello worldworld');
      expect(controller.selection.start, 11);
      expect(controller.selection.end, 16);
      expect(controller.document.revision, 1);

      controller.undo();
      expect(controller.document.text, 'Hello world');
      expect(controller.selection.isCollapsed, isTrue);
      expect(controller.selection.extentOffset, 0);

      controller.redo();
      expect(controller.document.text, 'Hello worldworld');
      expect(controller.selection.start, 11);
      expect(controller.selection.end, 16);
    });

    test('does not create history for an empty duplicate range', () {
      controller.duplicateRange(3, 3);

      expect(controller.document.text, 'Hello world');
      expect(controller.document.revision, 0);
      expect(controller.canUndo, isFalse);
    });

    group('line indentation', () {
      test('indents the current line when selection is collapsed', () {
        controller.setSelection(EditorSelection.collapsed(5));

        controller.indentLines();

        expect(controller.document.text, '  Hello world');
        expect(controller.selection.extentOffset, 7);
        expect(controller.document.revision, 1);
      });

      test('indents every line touched by a partial selection', () {
        controller.replaceText('one\ntwo\nthree');
        controller.selectRange(1, 7);

        controller.indentLines();

        expect(
          controller.document.text,
          '  one\n  two\nthree',
        );
        expect(controller.selection.baseOffset, 3);
        expect(controller.selection.extentOffset, 11);
      });

      test('does not indent the next line when selection ends at its start',
          () {
        controller.replaceText('one\ntwo');
        controller.selectRange(0, 4);

        controller.indentLines();

        expect(controller.document.text, '  one\ntwo');
      });

      test('preserves reverse selection direction', () {
        controller.replaceText('one\ntwo\nthree');
        controller.selectRange(7, 1);

        controller.indentLines();

        expect(controller.document.text, '  one\n  two\nthree');
        expect(controller.selection.baseOffset, 11);
        expect(controller.selection.extentOffset, 3);
      });

      test('outdents spaces and tabs without changing line content', () {
        controller.replaceText('  one\n\ttwo\n three');
        controller.selectRange(0, controller.document.text.length);

        controller.outdentLines();

        expect(controller.document.text, 'one\ntwo\nthree');
        expect(controller.selection.baseOffset, 0);
        expect(controller.selection.extentOffset, 13);
      });

      test('uses the configured indentation width', () {
        controller.replaceText('    first\n    second');
        controller.selectRange(0, controller.document.text.length);

        controller.outdentLines(indent: '    ');

        expect(controller.document.text, 'first\nsecond');
      });

      test('supports custom indentation when indenting', () {
        controller.replaceText('first\nsecond');
        controller.selectRange(0, controller.document.text.length);

        controller.indentLines(indent: '\t');

        expect(controller.document.text, '\tfirst\n\tsecond');
      });

      test('preserves LF, CRLF and CR line endings', () {
        controller.replaceText('a\r\nb\rc\r');
        controller.selectRange(0, controller.document.text.length);

        controller.indentLines(indent: '  ');

        expect(controller.document.text, '  a\r\n  b\r  c\r');
      });

      test('supports empty lines', () {
        controller.replaceText('first\n\nlast');
        controller.selectRange(0, controller.document.text.length);

        controller.indentLines();

        expect(controller.document.text, '  first\n  \n  last');
      });

      test('one undo restores the entire indentation operation', () {
        controller.replaceText('one\ntwo\nthree');
        controller.selectRange(0, controller.document.text.length);

        controller.indentLines();

        expect(controller.document.text, '  one\n  two\n  three');

        controller.undo();

        expect(controller.document.text, 'one\ntwo\nthree');
        expect(controller.selection.baseOffset, 0);
        expect(controller.selection.extentOffset, 13);

        controller.redo();

        expect(controller.document.text, '  one\n  two\n  three');
      });

      test('outdent does not create history when no indentation exists', () {
        controller.selectRange(0, controller.document.text.length);

        controller.outdentLines();

        expect(controller.document.text, 'Hello world');
        expect(controller.canUndo, isFalse);
        expect(controller.canRedo, isFalse);
        expect(controller.document.revision, 0);
      });

      test('indentation participates in a manual undo group', () {
        controller.replaceText('one\ntwo');
        controller.selectRange(0, controller.document.text.length);
        controller.beginUndoGroup();

        controller.indentLines();
        controller.endUndoGroup();

        expect(controller.document.text, '  one\n  two');

        controller.undo();

        expect(controller.document.text, 'one\ntwo');
      });

      test('rejects invalid indentation values', () {
        expect(
          () => controller.indentLines(indent: ''),
          throwsArgumentError,
        );

        expect(
          () => controller.outdentLines(indent: '\n'),
          throwsArgumentError,
        );

        expect(
          () => controller.indentLines(indent: '>'),
          throwsArgumentError,
        );

        expect(controller.document.text, 'Hello world');
        expect(controller.document.revision, 0);
        expect(controller.canUndo, isFalse);
      });
    });

    test('moves a range forward in the document', () {
      controller.moveRange(0, 5, 11);

      expect(controller.document.text, ' worldHello');
      expect(controller.selection.start, 6);
      expect(controller.selection.end, 11);
      expect(controller.document.revision, 1);
    });

    test('moves a range backward in the document', () {
      controller.moveRange(6, 11, 0);

      expect(controller.document.text, 'worldHello ');
      expect(controller.selection.start, 0);
      expect(controller.selection.end, 5);
    });

    test('move operation supports undo and redo', () {
      controller.moveRange(0, 5, 11);

      expect(controller.document.text, ' worldHello');

      controller.undo();
      expect(controller.document.text, 'Hello world');

      controller.redo();
      expect(controller.document.text, ' worldHello');
      expect(controller.selection.start, 6);
      expect(controller.selection.end, 11);
    });

    test('rejects moving a range into itself', () {
      expect(
        () => controller.moveRange(2, 8, 5),
        throwsArgumentError,
      );

      expect(controller.document.text, 'Hello world');
      expect(controller.document.revision, 0);
      expect(controller.canUndo, isFalse);
    });

    test('rejects invalid move destinations', () {
      expect(
        () => controller.moveRange(0, 5, -1),
        throwsRangeError,
      );

      expect(
        () => controller.moveRange(0, 5, 100),
        throwsRangeError,
      );

      expect(controller.document.text, 'Hello world');
      expect(controller.document.revision, 0);
      expect(controller.canUndo, isFalse);
    });

    test('copy and selection reject invalid offsets', () {
      expect(
        () => controller.copyRange(-1, 2),
        throwsRangeError,
      );

      expect(
        () => controller.selectRange(0, 100),
        throwsRangeError,
      );

      expect(controller.document.text, 'Hello world');
      expect(controller.document.revision, 0);
    });

    group('auto indentation', () {
      test('inserts a new line and preserves leading spaces', () {
        controller.replaceText('  hello');
        controller.setSelection(EditorSelection.collapsed(7));

        controller.insertNewLine();

        expect(controller.document.text, '  hello\n  ');
        expect(controller.selection.extentOffset, 10);
      });

      test('preserves tab indentation', () {
        controller.replaceText('\t\thello');
        controller.setSelection(EditorSelection.collapsed(7));

        controller.insertNewLine();

        expect(controller.document.text, '\t\thello\n\t\t');
      });

      test('splits the line at the cursor and copies indentation', () {
        controller.replaceText('    helloWorld');
        controller.setSelection(EditorSelection.collapsed(9));

        controller.insertNewLine();

        expect(controller.document.text, '    hello\n    World');
        expect(controller.selection.extentOffset, 14);
      });

      test('replaces selected text with a new line', () {
        controller.replaceText('  hello world');
        controller.selectRange(7, 13);

        controller.insertNewLine();

        expect(controller.document.text, '  hello\n  ');
        expect(controller.selection.isCollapsed, isTrue);
      });

      test('uses LF when the document has no existing line ending', () {
        controller.replaceText('first');
        controller.setSelection(EditorSelection.collapsed(5));

        controller.insertNewLine();

        expect(controller.document.text, 'first\n');
      });

      test('preserves CRLF line endings', () {
        controller.replaceText('first\r\nsecond');
        controller.setSelection(EditorSelection.collapsed(5));

        controller.insertNewLine();

        expect(controller.document.text, 'first\r\n\r\nsecond');
      });

      test('preserves CR line endings', () {
        controller.replaceText('first\rsecond');
        controller.setSelection(EditorSelection.collapsed(5));

        controller.insertNewLine();

        expect(controller.document.text, 'first\r\rsecond');
      });

      test('supports an empty document', () {
        controller.replaceText('');
        controller.insertNewLine();

        expect(controller.document.text, '\n');
        expect(controller.selection.extentOffset, 1);
      });

      test('one undo restores the original text and redo reapplies Enter', () {
        controller.replaceText('  hello');
        controller.setSelection(EditorSelection.collapsed(7));

        controller.insertNewLine();

        expect(controller.document.text, '  hello\n  ');

        controller.undo();
        expect(controller.document.text, '  hello');

        controller.redo();
        expect(controller.document.text, '  hello\n  ');
      });

      test('participates in a manual undo group', () {
        controller.replaceText('  hello');
        controller.beginUndoGroup();

        controller.setSelection(EditorSelection.collapsed(7));
        controller.insertNewLine();

        controller.endUndoGroup();

        expect(controller.document.text, '  hello\n  ');

        controller.undo();
        expect(controller.document.text, '  hello');
      });

      test('Enter closes the current typing group', () {
        controller.setSelection(EditorSelection.collapsed(11));
        controller.insertText('!');
        expect(controller.isTypingGroupOpen, isTrue);

        controller.insertNewLine();

        expect(controller.isTypingGroupOpen, isFalse);
        expect(controller.document.text, 'Hello world!\n');
      });
    });

    test('duplicate and move participate in a manual undo group', () {
      controller.beginUndoGroup();
      controller.duplicateRange(6, 11);
      controller.moveRange(0, 5, 11);
      controller.endUndoGroup();

      expect(controller.document.text, ' worldHelloworld');

      controller.undo();
      expect(controller.document.text, 'Hello world');
      expect(controller.canUndo, isFalse);
    });
  });

  group('Unicode boundary validation', () {
    late EditorController controller;

    setUp(() {
      controller = EditorController(
        document: const EditorDocument(
          id: 'unicode-boundaries',
          text: 'A😀B',
        ),
      );
    });

    tearDown(() async {
      await controller.dispose();
    });

    test('rejects selections that split a surrogate pair', () {
      expect(
        () => controller.setSelection(
          EditorSelection.collapsed(2),
        ),
        throwsRangeError,
      );

      expect(
        () => controller.selectRange(1, 2),
        throwsRangeError,
      );
    });

    test('rejects text ranges that split a surrogate pair', () {
      expect(
        () => controller.replaceRange(2, 3, 'x'),
        throwsRangeError,
      );

      expect(
        () => controller.replaceRange(1, 2, 'x'),
        throwsRangeError,
      );
    });

    test('rejects move destinations that split a surrogate pair', () {
      expect(
        () => controller.moveRange(0, 1, 2),
        throwsRangeError,
      );
    });
  });

  group('Undo/Redo batch coverage', () {
    late EditorController controller;

    setUp(() {
      controller = EditorController(
        document: const EditorDocument(
          id: 'undo-redo-batch',
          text: 'Hello world',
        ),
      );
    });

    tearDown(() async {
      await controller.dispose();
    });

    test('real cursor movement separates typing groups', () {
      controller.setSelection(EditorSelection.collapsed(11));
      controller.insertText('A');

      expect(controller.isTypingGroupOpen, isTrue);

      controller.moveLeft();

      expect(controller.isTypingGroupOpen, isFalse);

      controller.insertText('B');
      expect(controller.document.text, 'Hello worldBA');

      controller.undo();
      expect(controller.document.text, 'Hello worldA');

      controller.undo();
      expect(controller.document.text, 'Hello world');
      expect(controller.canUndo, isFalse);
    });

    test('undo and redo restore mixed editing operations in order', () {
      controller.setSelection(EditorSelection.collapsed(11));
      controller.insertText('!');

      controller.selectRange(6, 11);
      controller.replaceSelection('MobIDE');
      controller.deleteRange(5, 6);
      controller.replaceRange(5, 5, ' ');

      expect(controller.document.text, 'Hello MobIDE!');

      controller.undo();
      expect(controller.document.text, 'HelloMobIDE!');

      controller.undo();
      expect(controller.document.text, 'Hello MobIDE!');

      controller.undo();
      expect(controller.document.text, 'Hello world!');

      controller.undo();
      expect(controller.document.text, 'Hello world');
      expect(controller.canUndo, isFalse);

      controller.redo();
      expect(controller.document.text, 'Hello world!');

      controller.redo();
      expect(controller.document.text, 'Hello MobIDE!');

      controller.redo();
      expect(controller.document.text, 'HelloMobIDE!');

      controller.redo();
      expect(controller.document.text, 'Hello MobIDE!');
      expect(controller.canRedo, isFalse);
    });

    test('history respects the two MiB text limit', () async {
      final largeText = 'A' * 1100000;

      final largeController = EditorController(
        document: EditorDocument(
          id: 'history-memory-limit',
          text: largeText,
        ),
      );

      try {
        largeController.replaceText('B' * 1100000);
        largeController.replaceText('C' * 1100000);
        largeController.replaceText('D' * 1100000);

        expect(largeController.canUndo, isTrue);

        largeController.undo();
        expect(largeController.document.text, 'C' * 1100000);
        expect(largeController.canUndo, isFalse);
      } finally {
        await largeController.dispose();
      }
    });
  });

  group('Smart text selection', () {
    late EditorController controller;

    setUp(() {
      controller = EditorController(
        document: const EditorDocument(
          id: 'smart-selection',
          text: 'سلام_world 123! 😀',
        ),
      );
    });

    tearDown(() async {
      await controller.dispose();
    });

    test('selects Persian and English word characters together', () {
      final offset = controller.document.text.indexOf('world') + 2;

      controller.selectWordAt(offset);

      expect(
        controller.document.text.substring(
          controller.selection.start,
          controller.selection.end,
        ),
        'سلام_world',
      );
    });

    test('selects numbers and punctuation independently', () {
      final numberOffset = controller.document.text.indexOf('123') + 1;
      controller.selectWordAt(numberOffset);

      expect(
        controller.document.text.substring(
          controller.selection.start,
          controller.selection.end,
        ),
        '123',
      );

      final punctuationOffset = controller.document.text.indexOf('!');
      controller.selectWordAt(punctuationOffset);

      expect(
        controller.document.text.substring(
          controller.selection.start,
          controller.selection.end,
        ),
        '!',
      );
    });

    test('whitespace collapses selection at requested offset', () {
      final offset = controller.document.text.indexOf(' ');

      controller.selectWordAt(offset);

      expect(controller.selection.isCollapsed, isTrue);
      expect(controller.selection.extentOffset, offset);
    });

    test('selects line with LF without including line break by default',
        () async {
      final lineController = EditorController(
        document: const EditorDocument(
          id: 'line-lf',
          text: 'first\nsecond\nthird',
        ),
      );

      try {
        lineController.selectLineAt(8);

        expect(
          lineController.document.text.substring(
            lineController.selection.start,
            lineController.selection.end,
          ),
          'second',
        );

        lineController.selectLineAt(8, includeLineBreak: true);

        expect(
          lineController.document.text.substring(
            lineController.selection.start,
            lineController.selection.end,
          ),
          'second\n',
        );
      } finally {
        await lineController.dispose();
      }
    });

    test('selects CRLF line without splitting the line ending', () async {
      final lineController = EditorController(
        document: const EditorDocument(
          id: 'line-crlf',
          text: 'first\r\nsecond\r\nthird',
        ),
      );

      try {
        lineController.selectLineAt(8, includeLineBreak: true);

        expect(
          lineController.document.text.substring(
            lineController.selection.start,
            lineController.selection.end,
          ),
          'second\r\n',
        );

        // An offset on the LF half of CRLF still belongs to the prior line.
        lineController.selectLineAt(6);

        expect(
          lineController.document.text.substring(
            lineController.selection.start,
            lineController.selection.end,
          ),
          'first',
        );
      } finally {
        await lineController.dispose();
      }
    });

    test('preserves reverse selection while extending from its anchor', () {
      controller.selectRange(5, 3);

      controller.moveLeft(extendSelection: true);

      expect(controller.selection.baseOffset, 5);
      expect(controller.selection.extentOffset, 2);
      expect(controller.selection.start, 2);
      expect(controller.selection.end, 5);
    });

    group('Find and replace', () {
      late EditorController controller;

      setUp(() {
        controller = EditorController(
          document: const EditorDocument(
            id: 'find-replace',
            text: 'Hello world',
          ),
        );
      });

      tearDown(() async {
        await controller.dispose();
      });

      test('finds next and previous matches and wraps around', () {
        controller.replaceText('one two one');

        expect(controller.findNext('one'), isTrue);
        expect(controller.selection.start, 0);
        expect(controller.selection.end, 3);

        expect(controller.findNext('one'), isTrue);
        expect(controller.selection.start, 8);
        expect(controller.selection.end, 11);

        expect(controller.findNext('one'), isTrue);
        expect(controller.selection.start, 0);

        expect(controller.findPrevious('one'), isTrue);
        expect(controller.selection.start, 8);
      });

      test('supports case-insensitive search', () {
        controller.replaceText('Hello HELLO hello');

        expect(
          controller.findNext('hello', caseSensitive: false),
          isTrue,
        );
        expect(controller.selection.start, 0);

        expect(
          controller.findNext('hello', caseSensitive: true),
          isTrue,
        );
        expect(controller.selection.start, 12);
        expect(controller.selection.end, 17);
      });

      test('does not wrap when wrap is false', () {
        controller.replaceText('cat dog');

        expect(controller.findNext('cat', wrap: false), isTrue);
        expect(controller.findNext('cat', wrap: false), isFalse);

        controller.setSelection(EditorSelection.collapsed(0));
        expect(controller.findPrevious('dog', wrap: false), isFalse);
      });

      test('replaces the selected match as one undoable operation', () {
        controller.replaceText('cat cat');

        expect(controller.findNext('cat'), isTrue);
        expect(controller.replaceCurrent('cat', 'dog'), isTrue);
        expect(controller.document.text, 'dog cat');

        controller.undo();
        expect(controller.document.text, 'cat cat');
      });

      test('replace current rejects a non-matching selection', () {
        controller.replaceText('cat dog');
        controller.selectRange(0, 3);

        expect(controller.replaceCurrent('dog', 'fox'), isFalse);
        expect(controller.document.text, 'cat dog');
      });

      test('replace all is one undo and redo operation', () {
        controller.replaceText('cat cat cat');

        final count = controller.replaceAll('cat', 'tiger');

        expect(count, 3);
        expect(controller.document.text, 'tiger tiger tiger');

        controller.undo();
        expect(controller.document.text, 'cat cat cat');

        controller.redo();
        expect(controller.document.text, 'tiger tiger tiger');
      });

      test('replace all supports case-insensitive matching', () {
        controller.replaceText('Cat cat CAT');

        final count = controller.replaceAll(
          'cat',
          'dog',
          caseSensitive: false,
        );

        expect(count, 3);
        expect(controller.document.text, 'dog dog dog');
      });

      test('replace all keeps a caret at the start of a match', () {
        controller.replaceText('cat and cat');
        controller.setSelection(EditorSelection.collapsed(0));

        expect(controller.replaceAll('cat', 'tiger'), 2);
        expect(controller.document.text, 'tiger and tiger');
        expect(controller.selection.extentOffset, 0);
      });

      test('replace all with identical text does not create an undo step', () {
        controller.replaceText('cat cat');
        controller.selectRange(0, 3);

        final canUndoBefore = controller.canUndo;
        final selectionBefore = controller.selection;

        expect(controller.replaceAll('cat', 'cat'), 2);
        expect(controller.document.text, 'cat cat');
        expect(controller.canUndo, canUndoBefore);
        expect(controller.selection.baseOffset, selectionBefore.baseOffset);
        expect(controller.selection.extentOffset, selectionBefore.extentOffset);

        controller.undo();
        expect(controller.document.text, 'Hello world');
      });

      test('replace all preserves reverse selection direction', () {
        controller.replaceText('cat and dog and cat');
        controller.selectRange(18, 4);

        expect(controller.replaceAll('cat', 'tiger'), 2);
        expect(controller.document.text, 'tiger and dog and tiger');
        expect(controller.selection.baseOffset, 23);
        expect(controller.selection.extentOffset, 6);
      });

      test(
          'replace all adjusts selection after replacements of different lengths',
          () {
        controller.replaceText('a xx b xxx c');
        controller.setSelection(EditorSelection.collapsed(12));

        expect(controller.replaceAll('x', 'LONG'), 5);
        expect(controller.document.text, 'a LONGLONG b LONGLONGLONG c');
        expect(controller.selection.extentOffset, 27);
      });

      test('empty query and missing matches do not modify the document', () {
        controller.replaceText('hello world');

        expect(controller.findNext(''), isFalse);
        expect(controller.findPrevious(''), isFalse);
        expect(controller.replaceCurrent('', 'x'), isFalse);
        expect(controller.replaceAll('', 'x'), 0);
        expect(controller.replaceAll('missing', 'x'), 0);

        expect(controller.document.text, 'hello world');
      });

      test('search offsets remain correct around Unicode characters', () {
        controller.replaceText('😀 سلام 😀 سلام');

        expect(controller.findNext('سلام'), isTrue);
        expect(controller.selection.start, 3);
        expect(controller.selection.end, 7);

        expect(controller.findNext('سلام'), isTrue);
        expect(controller.selection.start, 11);
        expect(controller.selection.end, 15);
      });
    });
  });

  group('Line comment support', () {
    late EditorController controller;

    setUp(() {
      controller = EditorController(
        document: const EditorDocument(
          id: 'comment-test',
          text: 'Hello world',
        ),
      );
    });

    tearDown(() async {
      await controller.dispose();
    });

    test('comments selected lines after their indentation', () {
      controller.replaceText('  alpha\n\tbeta\n\n gamma');
      controller.selectRange(0, controller.document.text.length);

      controller.toggleLineComment(prefix: '//');

      expect(
        controller.document.text,
        '  // alpha\n\t// beta\n\n // gamma',
      );
    });

    test('toggles comments back off and preserves original text', () {
      controller.replaceText('  alpha\n\tbeta');
      controller.selectRange(0, controller.document.text.length);

      controller.toggleLineComment(prefix: '//');
      controller.toggleLineComment(prefix: '//');

      expect(controller.document.text, '  alpha\n\tbeta');
    });

    test('mixed commented and uncommented lines are not double-commented', () {
      controller.replaceText('// first\nsecond\n// third');
      controller.selectRange(0, controller.document.text.length);

      controller.toggleLineComment(prefix: '//');

      expect(
        controller.document.text,
        '// first\n// second\n// third',
      );
    });

    test('preserves reverse selection direction', () {
      controller.replaceText('one\ntwo');
      controller.selectRange(7, 0);

      controller.toggleLineComment(prefix: '//');

      expect(controller.document.text, '// one\n// two');
      expect(controller.selection.baseOffset, 13);
      expect(controller.selection.extentOffset, 3);
    });

    test('comments correctly with CRLF line endings', () {
      controller.replaceText('first\r\nsecond\r\nthird');
      controller.selectRange(0, controller.document.text.length);

      controller.toggleLineComment(prefix: '//');

      expect(
        controller.document.text,
        '// first\r\n// second\r\n// third',
      );
    });

    test('a collapsed selection affects only its current line', () {
      controller.replaceText('first\nsecond\nthird');
      controller.selectRange(8, 8);

      controller.toggleLineComment(prefix: '//');

      expect(controller.document.text, 'first\n// second\nthird');
    });

    test('rejects an empty or multiline comment prefix', () {
      expect(
        () => controller.toggleLineComment(prefix: ''),
        throwsArgumentError,
      );
      expect(
        () => controller.toggleLineComment(prefix: '//\n'),
        throwsArgumentError,
      );
    });

    test('comments can be undone and redone as one operation', () {
      controller.replaceText('first\nsecond');
      controller.selectRange(0, controller.document.text.length);

      controller.toggleLineComment(prefix: '//');
      expect(controller.document.text, '// first\n// second');

      controller.undo();
      expect(controller.document.text, 'first\nsecond');

      controller.redo();
      expect(controller.document.text, '// first\n// second');
    });
  });
}
