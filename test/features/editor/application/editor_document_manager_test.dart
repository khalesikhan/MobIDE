import 'package:flutter_test/flutter_test.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import 'package:mobide/features/editor/application/editor_document_manager.dart';

void main() {
  group('EditorDocumentManager', () {
    late EditorDocument initialDocument;
    late EditorDocumentManager manager;

    setUp(() {
      initialDocument = const EditorDocument(
        id: 'mobide-scratch',
        text: 'void main() {}',
      );
      manager = EditorDocumentManager(
        initialScratchDocument: initialDocument,
      );
    });

    test('retains the initial scratch document', () {
      expect(manager.scratchDocument, initialDocument);
      expect(manager.isScratchDirty, isFalse);
    });

    test('retains scratch edits without assigning a workspace path', () {
      const updatedDocument = EditorDocument(
        id: 'mobide-scratch',
        text: 'void main() { print("edited"); }',
        revision: 1,
      );

      manager.updateScratchDocument(updatedDocument);

      expect(manager.scratchDocument, updatedDocument);
      expect(manager.isScratchDirty, isTrue);
    });

    test('reports clean when the text returns to its initial content', () {
      manager.updateScratchDocument(
        const EditorDocument(
          id: 'mobide-scratch',
          text: 'temporary edit',
          revision: 1,
        ),
      );
      manager.updateScratchDocument(
        const EditorDocument(
          id: 'mobide-scratch',
          text: 'void main() {}',
          revision: 2,
        ),
      );

      expect(manager.isScratchDirty, isFalse);
    });

    test('marks a saved scratch snapshot clean', () {
      const edited = EditorDocument(
        id: 'mobide-scratch',
        text: 'edited content',
        revision: 1,
      );
      manager.updateScratchDocument(edited);
      manager.markScratchSaved(edited);

      expect(manager.scratchDocument, edited);
      expect(manager.isScratchDirty, isFalse);
    });

    test('preserves edits newer than the saved snapshot as dirty', () {
      const saved = EditorDocument(
        id: 'mobide-scratch',
        text: 'saved content',
        revision: 1,
      );
      const newer = EditorDocument(
        id: 'mobide-scratch',
        text: 'newer unsaved edit',
        revision: 2,
      );
      manager.updateScratchDocument(newer);
      manager.markScratchSaved(saved);

      expect(manager.scratchDocument, newer);
      expect(manager.isScratchDirty, isTrue);
    });

    test('discard restores the latest saved scratch content', () {
      const saved = EditorDocument(
        id: 'mobide-scratch',
        text: 'saved content',
        revision: 1,
      );
      const newer = EditorDocument(
        id: 'mobide-scratch',
        text: 'new unsaved edit',
        revision: 2,
      );

      manager.updateScratchDocument(saved);
      manager.markScratchSaved(saved);
      manager.updateScratchDocument(newer);
      manager.discardScratchChanges();

      expect(manager.scratchDocument.id, saved.id);
      expect(manager.scratchDocument.text, saved.text);
      expect(manager.scratchDocument.revision, 3);
      expect(manager.isScratchDirty, isFalse);
    });

    test('rejects a saved snapshot with a different ID', () {
      expect(
        () => manager.markScratchSaved(
          const EditorDocument(
            id: 'another-document',
            text: 'content',
          ),
        ),
        throwsArgumentError,
      );
    });

    test('rejects a saved snapshot with a newer revision', () {
      expect(
        () => manager.markScratchSaved(
          const EditorDocument(
            id: 'mobide-scratch',
            text: 'future content',
            revision: 1,
          ),
        ),
        throwsArgumentError,
      );
    });

    test('discard restores initial text and advances revision', () {
      manager.updateScratchDocument(
        const EditorDocument(
          id: 'mobide-scratch',
          text: 'edited content',
          revision: 3,
        ),
      );

      manager.discardScratchChanges();

      expect(manager.scratchDocument.id, 'mobide-scratch');
      expect(manager.scratchDocument.text, initialDocument.text);
      expect(manager.scratchDocument.revision, 4);
      expect(manager.isScratchDirty, isFalse);
    });

    test('discard does nothing when scratch is already clean', () {
      manager.discardScratchChanges();

      expect(manager.scratchDocument, initialDocument);
      expect(manager.isScratchDirty, isFalse);
    });

    test('rejects a document with a different ID', () {
      expect(
        () => manager.updateScratchDocument(
          const EditorDocument(
            id: 'another-document',
            text: 'content',
            revision: 1,
          ),
        ),
        throwsArgumentError,
      );
    });

    test('rejects a revision that moves backwards', () {
      manager.updateScratchDocument(
        const EditorDocument(
          id: 'mobide-scratch',
          text: 'edited content',
          revision: 2,
        ),
      );

      expect(
        () => manager.updateScratchDocument(
          const EditorDocument(
            id: 'mobide-scratch',
            text: 'older content',
            revision: 1,
          ),
        ),
        throwsArgumentError,
      );
    });
  });
}
