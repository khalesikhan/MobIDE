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
  /// Validates a batch of open-document path changes without mutating state.
  ///
  /// Every source must be open, every saved baseline must exist, and
  /// destinations must be unique and unoccupied by other open documents.
  void validateMovePaths(Map<String, String> pathMappings) {
    final normalizedMappings = <String, String>{};
    final destinations = <String>{};

    for (final entry in pathMappings.entries) {
      final sourcePath = normalizeWorkspacePath(entry.key);
      final destinationPath = normalizeWorkspacePath(entry.value);

      if (normalizedMappings.containsKey(sourcePath)) {
        throw ArgumentError('Duplicate source path: $sourcePath');
      }

      if (!destinations.add(destinationPath)) {
        throw ArgumentError('Duplicate destination path: $destinationPath');
      }

      normalizedMappings[sourcePath] = destinationPath;
    }

    for (final entry in normalizedMappings.entries) {
      final sourcePath = entry.key;
      final destinationPath = entry.value;

      if (!_documents.containsKey(sourcePath)) {
        throw StateError('Document is not open: $sourcePath');
      }

      if (!_savedTexts.containsKey(sourcePath)) {
        throw StateError('Saved baseline is missing: $sourcePath');
      }

      if (sourcePath != destinationPath &&
          _documents.containsKey(destinationPath)) {
        throw StateError('Document is already open: $destinationPath');
      }
    }
  }

  void movePath(String oldPath, String newPath) {
    movePaths({oldPath: newPath});
  }

  /// Moves multiple open documents atomically to their new workspace paths.
  ///
  /// All paths are normalized and validated before either internal map changes.
  /// Document objects and saved baselines are preserved, including dirty state.
  ///
  /// A destination occupied by any currently open document is rejected.
  void movePaths(Map<String, String> pathMappings) {
    if (pathMappings.isEmpty) return;

    validateMovePaths(pathMappings);

    final normalizedMappings = <String, String>{};
    for (final entry in pathMappings.entries) {
      normalizedMappings[normalizeWorkspacePath(entry.key)] =
          normalizeWorkspacePath(entry.value);
    }

    final nextDocuments = Map<String, EditorDocument>.of(_documents);
    final nextSavedTexts = Map<String, String>.of(_savedTexts);

    for (final entry in normalizedMappings.entries) {
      if (entry.key == entry.value) continue;

      nextDocuments.remove(entry.key);
      nextSavedTexts.remove(entry.key);
    }

    for (final entry in normalizedMappings.entries) {
      final sourcePath = entry.key;
      final destinationPath = entry.value;

      if (sourcePath == destinationPath) continue;

      nextDocuments[destinationPath] = _documents[sourcePath]!;
      nextSavedTexts[destinationPath] = _savedTexts[sourcePath]!;
    }

    _documents
      ..clear()
      ..addAll(nextDocuments);
    _savedTexts
      ..clear()
      ..addAll(nextSavedTexts);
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
