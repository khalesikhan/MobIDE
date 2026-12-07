import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobide_editor_flutter/mobide_editor_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FlutterTextEditorAdapter', () {
    late EditorController engine;
    late FlutterTextEditorAdapter adapter;

    setUp(() {
      engine = EditorController(
        document: const EditorDocument(
          id: 'adapter-test',
          text: 'Hello',
        ),
      );
      adapter = FlutterTextEditorAdapter();
    });

    tearDown(() async {
      await adapter.detach();
      await engine.dispose();
    });

    test('attaches and exposes the initial document text', () async {
      await adapter.attach(engine);

      expect(adapter.textController.text, 'Hello');
      expect(adapter.adapterName, 'FlutterTextEditorAdapter');
    });

    test('sends Flutter text changes to the engine', () async {
      await adapter.attach(engine);

      adapter.textController.selection =
          const TextSelection.collapsed(offset: 5);

      adapter.textController.value = const TextEditingValue(
        text: 'Hello MobIDE',
        selection: TextSelection.collapsed(offset: 12),
      );

      expect(engine.document.text, 'Hello MobIDE');
      expect(engine.selection.extentOffset, 12);
    });

    test('replaces Unicode surrogate pairs without splitting them', () async {
      await adapter.detach();
      await engine.dispose();

      engine = EditorController(
        document: const EditorDocument(
          id: 'unicode-test',
          text: 'A😀B',
        ),
      );
      adapter = FlutterTextEditorAdapter();

      await adapter.attach(engine);

      adapter.textController.selection = const TextSelection(
        baseOffset: 1,
        extentOffset: 3,
      );

      adapter.textController.value = const TextEditingValue(
        text: 'A😁B',
        selection: TextSelection.collapsed(offset: 3),
      );

      expect(engine.document.text, 'A😁B');
      expect(adapter.textController.text, 'A😁B');
      expect(engine.selection.extentOffset, 3);
    });

    test('receives engine document changes in Flutter', () async {
      await adapter.attach(engine);

      engine.selectRange(5, 5);
      engine.insertText(' MobIDE');

      await Future<void>.delayed(Duration.zero);
      expect(adapter.textController.text, 'Hello MobIDE');
      expect(adapter.textController.selection.extentOffset, 12);
    });

    test('synchronizes Flutter selection with the engine', () async {
      await adapter.attach(engine);

      adapter.textController.value = const TextEditingValue(
        text: 'Hello',
        selection: TextSelection(
          baseOffset: 1,
          extentOffset: 4,
        ),
      );

      expect(engine.selection.baseOffset, 1);
      expect(engine.selection.extentOffset, 4);
    });

    test('synchronizes engine selection with Flutter', () async {
      await adapter.attach(engine);

      engine.selectRange(1, 4);
      await Future<void>.delayed(Duration.zero);

      expect(adapter.textController.selection.baseOffset, 1);
      expect(adapter.textController.selection.extentOffset, 4);
    });

    test('inserts a new line at the end of the last line and preserves indentation', () async {
      await adapter.detach();
      await engine.dispose();

      engine = EditorController(
        document: const EditorDocument(
          id: 'indent-end-test',
          text: '  void main() {',
        ),
      );
      adapter = FlutterTextEditorAdapter();

      await adapter.attach(engine);

      adapter.textController.selection =
          const TextSelection.collapsed(offset: 15);

      expect(engine.selection.extentOffset, 15);

      adapter.textController.value = const TextEditingValue(
        text: '  void main() {\n',
        selection: TextSelection.collapsed(offset: 16),
      );

      const expected = '  void main() {\n  ';

      expect(engine.document.text, expected);
      expect(adapter.textController.text, expected);
      expect(engine.selection.extentOffset, 18);
    });

    test('inserts a new line before an existing line and preserves indentation', () async {
      await adapter.detach();
      await engine.dispose();

      engine = EditorController(
        document: const EditorDocument(
          id: 'indent-test',
          text: '  void main() {\n  print("done");',
        ),
      );
      adapter = FlutterTextEditorAdapter();

      await adapter.attach(engine);

      adapter.textController.selection =
          const TextSelection.collapsed(offset: 15);

      expect(engine.selection.extentOffset, 15);

      adapter.textController.value = const TextEditingValue(
        text: '  void main() {\n\n  print("done");',
        selection: TextSelection.collapsed(offset: 16),
      );

      const expected = '  void main() {\n  \n  print("done");';

      expect(engine.document.text, expected);
      expect(adapter.textController.text, expected);
      expect(engine.selection.extentOffset, 18);
    });

    test('does not overwrite engine state during synchronization', () async {
      await adapter.attach(engine);

      engine.replaceText('Updated');
      await Future<void>.delayed(Duration.zero);

      expect(adapter.textController.text, 'Updated');
      expect(engine.document.text, 'Updated');
    });

    test('detaches and releases the Flutter controller', () async {
      await adapter.attach(engine);

      final textController = adapter.textController;

      await adapter.detach();

      expect(() => adapter.textController, throwsStateError);
      expect(() => textController.addListener(() {}), throwsFlutterError);
    });

    test('cannot attach again after detach', () async {
      await adapter.attach(engine);
      await adapter.detach();

      await expectLater(
        adapter.attach(engine),
        throwsStateError,
      );
    });

    test('cannot attach the same adapter twice', () async {
      await adapter.attach(engine);

      await expectLater(
        adapter.attach(engine),
        throwsStateError,
      );
    });
  });

  group('Unicode selection normalization', () {
    test('normalizes a selection inside a surrogate pair', () async {
      final engine = EditorController(
        document: const EditorDocument(
          id: 'unicode-adapter',
          text: 'A😀B',
        ),
      );
      final adapter = FlutterTextEditorAdapter();

      await adapter.attach(engine);

      try {
        adapter.textController.selection =
            const TextSelection.collapsed(offset: 2);

        expect(engine.selection.baseOffset, 1);
        expect(engine.selection.extentOffset, 1);
      } finally {
        await adapter.detach();
        await engine.dispose();
      }
    });
  });


group('Reverse selection synchronization', () {
  test('preserves base and extent offsets in both directions', () async {
    final engine = EditorController(
      document: const EditorDocument(
        id: 'reverse-selection-adapter',
        text: 'MobIDE editor',
      ),
    );
    final adapter = FlutterTextEditorAdapter();

    await adapter.attach(engine);

    try {
      engine.selectRange(8, 2);
      await Future<void>.delayed(Duration.zero);

      expect(adapter.textController.selection.baseOffset, 8);
      expect(adapter.textController.selection.extentOffset, 2);

      adapter.textController.selection = const TextSelection(
        baseOffset: 7,
        extentOffset: 1,
      );

      expect(engine.selection.baseOffset, 7);
      expect(engine.selection.extentOffset, 1);
    } finally {
      await adapter.detach();
      await engine.dispose();
    }
  });
});


}
