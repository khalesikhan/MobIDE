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

    test('forwards diagnostics to the syntax text controller', () async {
      await adapter.attach(engine);

      const diagnostic = EditorDiagnostic(
        code: 'test_error',
        message: 'Test diagnostic',
        severity: DiagnosticSeverity.error,
        startOffset: 0,
        length: 5,
      );

      adapter.updateDiagnostics(const [diagnostic]);

      final controller = adapter.textController;
      expect(controller, isA<SyntaxTextEditingController>());
      expect(
        (controller as SyntaxTextEditingController).diagnostics,
        [diagnostic],
      );
    });

    test('rejects diagnostics after detach', () async {
      await adapter.attach(engine);
      await adapter.detach();

      expect(
        () => adapter.updateDiagnostics(const []),
        throwsStateError,
      );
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
    } finally {
      await adapter.detach();
      await engine.dispose();
    }
  });
});




group('Automatic bracket and quote pairing', () {
  test('inserts matching pairs and supports one-step undo and redo', () async {
    final pairs = <String, String>{
      '(': ')',
      '[': ']',
      '{': '}',
      "'": "'",
      '"': '"',
    };

    for (final entry in pairs.entries) {
      final engine = EditorController(
        document: const EditorDocument(id: 'auto-pair-test', text: ''),
      );
      final adapter = FlutterTextEditorAdapter();

      await adapter.attach(engine);
      try {
        adapter.textController.value = TextEditingValue(
          text: entry.key,
          selection: const TextSelection.collapsed(offset: 1),
        );

        expect(engine.document.text, '${entry.key}${entry.value}');
        expect(engine.selection.extentOffset, 1);
        expect(adapter.textController.text, '${entry.key}${entry.value}');
        expect(adapter.textController.selection.extentOffset, 1);

        engine.undo();
        expect(engine.document.text, '');

        engine.redo();
        expect(engine.document.text, '${entry.key}${entry.value}');
        expect(engine.selection.extentOffset, 1);
      } finally {
        await adapter.detach();
        await engine.dispose();
      }
    }
  });

  test('typing an existing closer moves over it without duplication', () async {
    final engine = EditorController(
      document: const EditorDocument(id: 'skip-closer-test', text: ')'),
    );
    final adapter = FlutterTextEditorAdapter();
    await adapter.attach(engine);

    try {
      adapter.textController.selection =
          const TextSelection.collapsed(offset: 0);

      adapter.textController.value = const TextEditingValue(
        text: '))',
        selection: TextSelection.collapsed(offset: 1),
      );

      expect(engine.document.text, ')');
      expect(adapter.textController.text, ')');
      expect(engine.canUndo, false);
    } finally {
      await adapter.detach();
      await engine.dispose();
    }
  });

  test('backspace between an empty pair removes both as one undo step', () async {
    final engine = EditorController(
      document: const EditorDocument(id: 'pair-backspace-test', text: '()'),
    );
    final adapter = FlutterTextEditorAdapter();
    await adapter.attach(engine);

    try {
      adapter.textController.selection =
          const TextSelection.collapsed(offset: 1);

      adapter.textController.value = const TextEditingValue(
        text: ')',
        selection: TextSelection.collapsed(offset: 0),
      );

      expect(engine.document.text, '');
      expect(adapter.textController.text, '');
      expect(engine.selection.extentOffset, 0);

      engine.undo();
      expect(engine.document.text, '()');

      engine.redo();
      expect(engine.document.text, '');
    } finally {
      await adapter.detach();
      await engine.dispose();
    }
  });

  test('does not auto-pair a quote inside a word', () async {
    final engine = EditorController(
      document: const EditorDocument(id: 'quote-word-test', text: 'name'),
    );
    final adapter = FlutterTextEditorAdapter();
    await adapter.attach(engine);

    try {
      adapter.textController.selection =
          const TextSelection.collapsed(offset: 2);

      adapter.textController.value = const TextEditingValue(
        text: "na'me",
        selection: TextSelection.collapsed(offset: 3),
      );

      expect(engine.document.text, "na'me");
      expect(engine.selection.extentOffset, 3);
    } finally {
      await adapter.detach();
      await engine.dispose();
    }
  });



  test('composing-only updates do not split a typing undo group', () async {
    final engine = EditorController(
      document: const EditorDocument(id: 'ime-undo-test', text: ''),
    );
    final adapter = FlutterTextEditorAdapter();
    await adapter.attach(engine);

    try {
      adapter.textController.value = const TextEditingValue(
        text: 'a',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 1),
      );

      adapter.textController.value = const TextEditingValue(
        text: 'a',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 1, end: 1),
      );
      expect(engine.selection.extentOffset, 1);

      adapter.textController.value = const TextEditingValue(
        text: 'ab',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 1, end: 2),
      );

      engine.undo();
      expect(engine.document.text, '');
    } finally {
      await adapter.detach();
      await engine.dispose();
    }
  });


  test('does not apply smart indentation during IME composition', () async {
    final engine = EditorController(
      document: const EditorDocument(
        id: 'ime-smart-enter-test',
        text: '  value',
      ),
    );
    final adapter = FlutterTextEditorAdapter();
    await adapter.attach(engine);

    try {
      adapter.textController.value = const TextEditingValue(
        text: '  value',
        selection: TextSelection.collapsed(offset: 2),
      );

      adapter.textController.value = const TextEditingValue(
        text: '  \nvalue',
        selection: TextSelection.collapsed(offset: 3),
        composing: TextRange(start: 2, end: 3),
      );

      expect(engine.document.text, '  \nvalue');
      expect(adapter.textController.text, '  \nvalue');
      expect(engine.selection.extentOffset, 3);
    } finally {
      await adapter.detach();
      await engine.dispose();
    }
  });

  test('does not auto-pair characters during IME composition', () async {
    final engine = EditorController(
      document: const EditorDocument(id: 'ime-auto-pair-test', text: ''),
    );
    final adapter = FlutterTextEditorAdapter();
    await adapter.attach(engine);

    try {
      adapter.textController.value = const TextEditingValue(
        text: '(',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 1),
      );

      expect(engine.document.text, '(');
      expect(adapter.textController.text, '(');
    } finally {
      await adapter.detach();
      await engine.dispose();
    }
  });

  test('preserves valid composing range during Engine selection sync', () async {
    final engine = EditorController(
      document: const EditorDocument(id: 'ime-selection-test', text: 'abc'),
    );
    final adapter = FlutterTextEditorAdapter();
    await adapter.attach(engine);

    try {
      adapter.textController.value = const TextEditingValue(
        text: 'abc',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 2),
      );
      await Future<void>.delayed(Duration.zero);

      engine.selectRange(3, 3);
      await Future<void>.delayed(Duration.zero);

      expect(
        adapter.textController.value.composing,
        const TextRange(start: 0, end: 2),
      );
    } finally {
      await adapter.detach();
      await engine.dispose();
    }
  });

  test('clears composing when an external document change replaces text',
      () async {
    final engine = EditorController(
      document: const EditorDocument(id: 'ime-external-change-test', text: 'abc'),
    );
    final adapter = FlutterTextEditorAdapter();
    await adapter.attach(engine);

    try {
      adapter.textController.value = const TextEditingValue(
        text: 'abc',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      );
      await Future<void>.delayed(Duration.zero);

      engine.replaceRange(0, 3, 'changed');
      await Future<void>.delayed(Duration.zero);

      expect(adapter.textController.text, 'changed');
      expect(
        adapter.textController.value.composing,
        TextRange.empty,
      );
    } finally {
      await adapter.detach();
      await engine.dispose();
    }
  });


  test('does not skip an existing closer during IME composition', () async {
    final engine = EditorController(
      document: const EditorDocument(id: 'ime-skip-closer-test', text: ')'),
    );
    final adapter = FlutterTextEditorAdapter();
    await adapter.attach(engine);

    try {
      adapter.textController.value = const TextEditingValue(
        text: '))',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 1),
      );

      expect(engine.document.text, '))');
      expect(adapter.textController.text, '))');
    } finally {
      await adapter.detach();
      await engine.dispose();
    }
    });

  });
}
