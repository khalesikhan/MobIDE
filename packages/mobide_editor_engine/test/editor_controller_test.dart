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
          EditorSelection(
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

    test('does not allow operations after disposal', () async {
      await controller.dispose();

      expect(controller.isDisposed, isTrue);

      expect(
        () => controller.replaceText('Invalid'),
        throwsStateError,
      );

      expect(
        () => controller.undo(),
        throwsStateError,
      );

      expect(
        () => controller.redo(),
        throwsStateError,
      );

      await controller.dispose();
    });
  });
}
