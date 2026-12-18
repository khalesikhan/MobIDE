import '../models/editor_document.dart';
import 'workspace_file.dart';

abstract interface class OpenDocumentReader {
  Map<String, EditorDocument> get documentsByPath;

  int get length;
  bool get isEmpty;
  bool get isNotEmpty;

  List<EditorDocument> get documents;

  bool isOpen(String path);
  EditorDocument? get(String path);
  bool isDirty(String path);
}

class OpenDocumentStore implements OpenDocumentReader {
  final Map<String, EditorDocument> _documents = {};
  final Map<String, String> _savedTexts = {};

  /// An immutable snapshot of open documents keyed by workspace-relative path.
  Map<String, EditorDocument> get documentsByPath =>
      Map<String, EditorDocument>.unmodifiable(_documents);

  int get length => _documents.length;

  bool get isEmpty => _documents.isEmpty;

  bool get isNotEmpty => _documents.isNotEmpty;

  List<EditorDocument> get documents =>
      List<EditorDocument>.unmodifiable(_documents.values);

  bool isOpen(String path) =>
      _documents.containsKey(normalizeWorkspacePath(path));

  EditorDocument? get(String path) => _documents[normalizeWorkspacePath(path)];

  void open(
    String path,
    EditorDocument document, {
    String? savedText,
  }) {
    final normalizedPath = normalizeWorkspacePath(path);

    if (_documents.containsKey(normalizedPath)) {
      throw StateError('Document is already open: $normalizedPath');
    }

    if (_documents.values.any((item) => item.id == document.id)) {
      throw StateError('Document ID is already in use: ${document.id}');
    }

    _documents[normalizedPath] = document;
    _savedTexts[normalizedPath] = savedText ?? document.text;
  }

  void update(String path, EditorDocument document) {
    final normalizedPath = normalizeWorkspacePath(path);
    final current = _documents[normalizedPath];

    if (current == null) {
      throw StateError('Document is not open: $normalizedPath');
    }

    if (current.id != document.id) {
      throw ArgumentError(
        'Updated document ID does not match the open document.',
      );
    }

    if (document.revision < current.revision) {
      throw StateError('Document revision cannot move backwards.');
    }

    _documents[normalizedPath] = document;
  }

  bool isDirty(String path) {
    final normalizedPath = normalizeWorkspacePath(path);
    final document = _documents[normalizedPath];

    if (document == null) {
      throw StateError('Document is not open: $normalizedPath');
    }

    return document.text != _savedTexts[normalizedPath];
  }

  void markSaved(String path) {
    final normalizedPath = normalizeWorkspacePath(path);
    final document = _documents[normalizedPath];

    if (document == null) {
      throw StateError('Document is not open: $normalizedPath');
    }

    _savedTexts[normalizedPath] = document.text;
  }

  EditorDocument? close(
    String path, {
    bool discardChanges = false,
  }) {
    final normalizedPath = normalizeWorkspacePath(path);
    final document = _documents[normalizedPath];

    if (document == null) {
      return null;
    }

    if (document.text != _savedTexts[normalizedPath] && !discardChanges) {
      throw StateError(
        'Document has unsaved changes: $normalizedPath',
      );
    }

    _savedTexts.remove(normalizedPath);
    return _documents.remove(normalizedPath);
  }

  /// Moves an open document and its saved baseline to another workspace path.
  ///
  /// The document identity and its dirty state are preserved.
  void movePath(String oldPath, String newPath) {
    final sourcePath = normalizeWorkspacePath(oldPath);
    final destinationPath = normalizeWorkspacePath(newPath);
    final document = _documents[sourcePath];

    if (document == null) {
      throw StateError('Document is not open: $sourcePath');
    }

    if (sourcePath == destinationPath) {
      return;
    }

    if (_documents.containsKey(destinationPath)) {
      throw StateError('Document is already open: $destinationPath');
    }

    final savedText = _savedTexts[sourcePath];
    if (savedText == null) {
      throw StateError('Saved baseline is missing: $sourcePath');
    }

    _documents.remove(sourcePath);
    _savedTexts.remove(sourcePath);

    _documents[destinationPath] = document;
    _savedTexts[destinationPath] = savedText;
  }

  void clear({bool discardChanges = false}) {
    final hasUnsavedChanges = _documents.entries.any(
      (entry) => entry.value.text != _savedTexts[entry.key],
    );

    if (hasUnsavedChanges && !discardChanges) {
      throw StateError(
        'Workspace contains documents with unsaved changes.',
      );
    }

    _documents.clear();
    _savedTexts.clear();
  }
}
