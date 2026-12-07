import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:test/test.dart';

void main() {
  group('EditorHistoryState', () {
    test('compares values and calculates a consistent hash code', () {
      const first = EditorHistoryState(
        canUndo: true,
        canRedo: false,
        isUndoGroupOpen: false,
        isTypingGroupOpen: true,
      );

      const second = EditorHistoryState(
        canUndo: true,
        canRedo: false,
        isUndoGroupOpen: false,
        isTypingGroupOpen: true,
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });
  });

  group('EditorController history state', () {
    late EditorController controller;

    setUp(() {
      controller = EditorController(
        document: const EditorDocument(
          id: 'history-test',
          text: 'Hello',
        ),
      );
    });

    tearDown(() async {
      await controller.dispose();
    });

    test('publishes typing and undo availability changes', () async {
      final states = <EditorHistoryState>[];
      final subscription = controller.historyChanges.listen(states.add);

      controller.insertText('!');
      await Future<void>.delayed(Duration.zero);

      expect(controller.historyState.canUndo, isTrue);
      expect(controller.historyState.isTypingGroupOpen, isTrue);
      expect(states, isNotEmpty);
      expect(states.last.canUndo, isTrue);
      expect(states.last.isTypingGroupOpen, isTrue);

      await subscription.cancel();
    });

    test('publishes undo group opening and closing', () async {
      final states = <EditorHistoryState>[];
      final subscription = controller.historyChanges.listen(states.add);

      controller.beginUndoGroup();
      await Future<void>.delayed(Duration.zero);

      expect(controller.historyState.isUndoGroupOpen, isTrue);
      expect(states.last.isUndoGroupOpen, isTrue);
      expect(states.last.canUndo, isFalse);

      controller.insertText('!');
      controller.endUndoGroup();
      await Future<void>.delayed(Duration.zero);

      expect(controller.historyState.isUndoGroupOpen, isFalse);
      expect(states.last.isUndoGroupOpen, isFalse);
      expect(controller.historyState.canUndo, isTrue);
      expect(states.last.canUndo, isTrue);

      await subscription.cancel();
    });

    test('updates canUndo and canRedo after undo and redo', () async {
      controller.replaceText('Hello!');
      controller.undo();
      await Future<void>.delayed(Duration.zero);

      expect(controller.canUndo, isFalse);
      expect(controller.canRedo, isTrue);
      expect(controller.historyState.canRedo, isTrue);

      controller.redo();
      await Future<void>.delayed(Duration.zero);

      expect(controller.canUndo, isTrue);
      expect(controller.canRedo, isFalse);
      expect(controller.historyState.canUndo, isTrue);
    });

    test('closes typing group after timeout', () async {
      final timedController = EditorController(
        document: const EditorDocument(
          id: 'typing-timeout-test',
          text: '',
        ),
        typingGroupTimeout: const Duration(milliseconds: 20),
      );

      try {
        timedController.insertText('A');
        expect(timedController.historyState.isTypingGroupOpen, isTrue);

        await Future<void>.delayed(const Duration(milliseconds: 80));

        expect(timedController.historyState.isTypingGroupOpen, isFalse);
        expect(timedController.historyState.canUndo, isTrue);
      } finally {
        await timedController.dispose();
      }
    });
  });
}
