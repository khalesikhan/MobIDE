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
          const EditorSelection(
            baseOffset: -1,
            extentOffset: 0,
          ),
        ),
        throwsRangeError,
      );
    });

    test('does not allow operations after disposal', () async {
      await controller.dispose();

      expect(controller.isDisposed, isTrue);

      expect(
        () => controller.replaceText('Invalid'),
        throwsStateError,
      );

      await controller.dispose();
    });
  });
}
