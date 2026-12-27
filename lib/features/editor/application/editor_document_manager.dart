import 'package:mobide_editor_engine/mobide_editor_engine.dart';

/// Keeps the pathless scratch document separate from workspace files.
class EditorDocumentManager {
  EditorDocumentManager({
    required EditorDocument initialScratchDocument,
  })  : _scratchDocument = initialScratchDocument,
        _initialScratchText = initialScratchDocument.text;

  EditorDocument _scratchDocument;
  String _initialScratchText;

  /// The latest in-memory version of the scratch document.
  EditorDocument get scratchDocument => _scratchDocument;

  /// Whether the scratch document differs from its initial content.
  bool get isScratchDirty => _scratchDocument.text != _initialScratchText;

  /// Retains the latest editor state without assigning a workspace path.
  void updateScratchDocument(EditorDocument document) {
    if (document.id != _scratchDocument.id) {
      throw ArgumentError.value(
        document.id,
        'document.id',
        'The scratch document ID cannot change.',
      );
    }

    if (document.revision < _scratchDocument.revision) {
      throw ArgumentError.value(
        document.revision,
        'document.revision',
        'The scratch document revision cannot move backwards.',
      );
    }

    _scratchDocument = document;
  }

  /// Marks a saved snapshot as the baseline without losing newer edits.
  void markScratchSaved(EditorDocument savedDocument) {
    if (savedDocument.id != _scratchDocument.id) {
      throw ArgumentError.value(savedDocument.id, 'savedDocument.id');
    }
    if (savedDocument.revision > _scratchDocument.revision) {
      throw ArgumentError.value(
        savedDocument.revision,
        'savedDocument.revision',
      );
    }
    _initialScratchText = savedDocument.text;
  }

  /// Restores the original scratch content and advances its revision.
  void discardScratchChanges() {
    if (!isScratchDirty) return;

    _scratchDocument = EditorDocument(
      id: _scratchDocument.id,
      text: _initialScratchText,
      revision: _scratchDocument.revision + 1,
    );
  }
}
