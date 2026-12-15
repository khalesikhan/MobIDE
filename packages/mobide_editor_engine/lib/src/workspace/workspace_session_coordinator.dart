import 'dart:async';
import 'package:path/path.dart' as p;

import '../analysis/analysis_configuration.dart';
import '../analysis/dart_analysis_context_manager.dart';
import '../analysis/dart_project_analysis_service.dart';
import '../diagnostics/editor_diagnostic.dart';
import '../controllers/editor_controller.dart';
import '../models/editor_document.dart';
import 'editor_workspace.dart';
import 'open_document_store.dart';
import 'workspace_snapshot.dart';
import 'workspace_file.dart';

/// Owns the analysis and document state for one workspace session.
///
/// Workspace mutations and snapshot updates should be coordinated through
/// this session to prevent analysis from observing intermediate states.
class WorkspaceSessionCoordinator {
  WorkspaceSessionCoordinator._({
    required EditorWorkspace workspace,
    required OpenDocumentStore openDocuments,
    required this.configuration,
    required WorkspaceSnapshot initialSnapshot,
    required DartAnalysisContextManager contextManager,
    required Duration analysisDebounce,
  })  : _workspace = workspace,
        _openDocuments = openDocuments,
        _snapshot = initialSnapshot,
        _contextManager = contextManager,
        _analysisDebounce = analysisDebounce,
        _analysisService = DartProjectAnalysisService(
          contextManager: contextManager,
        );

  /// Creates a session and its initial workspace analysis context.
  static Future<WorkspaceSessionCoordinator> create({
    required EditorWorkspace workspace,
    required AnalysisConfiguration configuration,
    Duration analysisDebounce = const Duration(milliseconds: 300),
  }) async {
    if (analysisDebounce.isNegative) {
      throw ArgumentError.value(
        analysisDebounce,
        'analysisDebounce',
        'Must not be negative.',
      );
    }

    final documentStore = OpenDocumentStore();

    final initialSnapshot = await WorkspaceSnapshot.capture(
      workspace: workspace,
      openDocuments: documentStore,
    );

    final contextManager = DartAnalysisContextManager(
      snapshot: initialSnapshot,
      configuration: configuration,
    );

    final session = WorkspaceSessionCoordinator._(
      workspace: workspace,
      openDocuments: documentStore,
      configuration: configuration,
      initialSnapshot: initialSnapshot,
      contextManager: contextManager,
      analysisDebounce: analysisDebounce,
    );

    session._scheduleAnalysis(immediate: true);
    return session;
  }

  /// The workspace owned by this session.
  final EditorWorkspace _workspace;

  /// The open-document store owned by this session.
  final OpenDocumentStore _openDocuments;

  /// Read-only access to the open documents in this session.
  OpenDocumentReader get openDocuments => _openDocuments;

  final AnalysisConfiguration configuration;
  final DartAnalysisContextManager _contextManager;
  final DartProjectAnalysisService _analysisService;
  final Duration _analysisDebounce;
  final StreamController<List<EditorDiagnostic>> _diagnosticsController =
      StreamController<List<EditorDiagnostic>>.broadcast(sync: true);
  final Map<String, List<EditorDiagnostic>> _diagnosticsByPath = {};
  final Set<String> _pendingAnalysisPaths = {};
  List<EditorDiagnostic> _publishedDiagnostics = const [];
  Timer? _analysisTimer;
  int _analysisGeneration = 0;

  WorkspaceSnapshot _snapshot;

  WorkspaceSnapshot get snapshot => _snapshot;

  /// Emits the complete current set of workspace diagnostics.
  Stream<List<EditorDiagnostic>> get diagnosticsStream =>
      _diagnosticsController.stream;

  /// The latest complete set of workspace diagnostics.
  List<EditorDiagnostic> get diagnostics => _publishedDiagnostics;

  bool _disposed = false;
  final Map<String, EditorController> _controllers = {};
  final Map<String, StreamSubscription<EditorDocument>> _subscriptions = {};
  Future<void>? _disposeFuture;
  Future<void> _operationTail = Future<void>.value();

  bool get isDisposed => _disposed;

  /// Serializes session-level operations.
  ///
  /// A failed operation does not block subsequent operations.
  Future<T> _runExclusive<T>(
    Future<T> Function() operation,
  ) {
    final previous = _operationTail;
    final completer = Completer<void>();
    _operationTail = completer.future;

    return previous.then((_) => operation()).whenComplete(() {
      completer.complete();
    });
  }

  void _enqueueStreamOperation(Future<void> Function() operation) {
    final zone = Zone.current;

    unawaited(
      _runExclusive<void>(operation).catchError(
        (Object error, StackTrace stackTrace) {
          zone.handleUncaughtError(error, stackTrace);
        },
      ),
    );
  }

  void _scheduleAnalysis({
    bool immediate = false,
    Iterable<String> affectedPaths = const [],
  }) {
    if (_disposed) return;

    _pendingAnalysisPaths.addAll(affectedPaths);
    final generation = ++_analysisGeneration;
    _analysisTimer?.cancel();
    _analysisTimer = Timer(
      immediate ? Duration.zero : _analysisDebounce,
      () {
        _enqueueStreamOperation(
          () => _analyzeLatestSnapshot(generation),
        );
      },
    );
  }

  Future<void> _analyzeLatestSnapshot(int generation) async {
    if (_disposed || generation != _analysisGeneration) return;

    _synchronizeAttachedDocuments();
    final nextSnapshot = await WorkspaceSnapshot.capture(
      workspace: _workspace,
      openDocuments: openDocuments,
    );

    if (generation != _analysisGeneration) return;

    late final Set<String> affectedPaths;
    try {
      affectedPaths = await _analysisService.updateWorkspace(nextSnapshot);
      _snapshot = nextSnapshot;
    } catch (_) {
      if (identical(_contextManager.snapshot, nextSnapshot)) {
        _snapshot = nextSnapshot;
      }
      rethrow;
    }

    if (generation != _analysisGeneration) return;

    final currentDartPaths = nextSnapshot.contents.keys
        .where((path) => p.extension(path) == '.dart')
        .toSet();

    final nextDiagnostics = <String, List<EditorDiagnostic>>{
      for (final entry in _diagnosticsByPath.entries)
        if (currentDartPaths.contains(entry.key)) entry.key: entry.value,
    };

    final pathsToAnalyze = <String>{
      ...affectedPaths,
      ..._pendingAnalysisPaths,
    };
    if (_diagnosticsByPath.isEmpty) {
      pathsToAnalyze.addAll(currentDartPaths);
    }

    final sortedPaths = pathsToAnalyze.where(currentDartPaths.contains).toList()
      ..sort();

    for (final relativePath in sortedPaths) {
      if (generation != _analysisGeneration || _disposed) return;

      final absolutePath = p.join(nextSnapshot.rootPath, relativePath);
      final fileDiagnostics = await _analysisService.analyzeFile(absolutePath);

      if (generation != _analysisGeneration || _disposed) return;
      nextDiagnostics[relativePath] = fileDiagnostics;
    }

    if (generation != _analysisGeneration || _disposed) return;

    _pendingAnalysisPaths.clear();
    _diagnosticsByPath
      ..clear()
      ..addAll(nextDiagnostics);
    _publishDiagnostics();
  }

  void _publishDiagnostics() {
    final paths = _diagnosticsByPath.keys.toList()..sort();
    final result = <EditorDiagnostic>[];

    for (final path in paths) {
      result.addAll(_diagnosticsByPath[path]!);
    }

    _publishedDiagnostics = List<EditorDiagnostic>.unmodifiable(result);

    if (!_diagnosticsController.isClosed) {
      _diagnosticsController.add(_publishedDiagnostics);
    }
  }

  void _ensureActive() {
    if (_disposed) {
      throw StateError(
        'WorkspaceSessionCoordinator has been disposed.',
      );
    }
  }

  /// Attaches an editor controller to a workspace-relative document path.
  void _syncControllerDocument(String path) {
    final controller = _controllers[path];
    if (controller == null) return;

    if (controller.isDisposed) {
      throw StateError(
        'Attached EditorController has been disposed: $path',
      );
    }

    final latest = controller.document;
    final stored = _openDocuments.get(path);

    if (stored == null ||
        latest.id != stored.id ||
        latest.revision < stored.revision) {
      throw StateError('Attached document state is inconsistent: $path');
    }

    if (latest.revision == stored.revision) {
      if (latest.text != stored.text) {
        throw StateError('Document text changed without a revision: $path');
      }
      return;
    }

    _openDocuments.update(path, latest);
  }

  void _synchronizeAttachedDocuments() {
    for (final path in _controllers.keys.toList()) {
      _syncControllerDocument(path);
    }
  }

  Future<void> attachDocument(
    String path,
    EditorController controller, {
    String? savedText,
  }) {
    return _runExclusive(() async {
      _ensureActive();

      if (controller.isDisposed) {
        throw StateError('Cannot attach a disposed EditorController.');
      }

      final normalizedPath = normalizeWorkspacePath(path);

      if (_controllers.containsKey(normalizedPath)) {
        throw StateError('A controller is already attached: $normalizedPath');
      }

      if (_controllers.values
          .any((attached) => identical(attached, controller))) {
        throw StateError(
            "This EditorController is already attached to another document.");
      }

      final document = controller.document;
      final stored = _openDocuments.get(normalizedPath);

      if (stored == null) {
        _openDocuments.open(
          normalizedPath,
          document,
          savedText: savedText,
        );
      } else if (stored.id != document.id ||
          stored.revision != document.revision ||
          stored.text != document.text) {
        throw StateError(
          'EditorController does not match the open document: $normalizedPath',
        );
      }

      _controllers[normalizedPath] = controller;

      final subscription = controller.documentChanges.listen(
        (updated) {
          _enqueueStreamOperation(() async {
            if (_disposed ||
                !identical(_controllers[normalizedPath], controller) ||
                !_openDocuments.isOpen(normalizedPath)) {
              return;
            }

            final stored = _openDocuments.get(normalizedPath);
            if (stored == null ||
                stored.id != updated.id ||
                updated.revision <= stored.revision) {
              return;
            }

            _openDocuments.update(normalizedPath, updated);
            _scheduleAnalysis();
          });
        },
        onDone: () {
          _enqueueStreamOperation(() async {
            if (_disposed ||
                !identical(_controllers[normalizedPath], controller)) {
              return;
            }

            _controllers.remove(normalizedPath);
            _subscriptions.remove(normalizedPath);
          });
        },
      );
      _subscriptions[normalizedPath] = subscription;
      _scheduleAnalysis(immediate: true);
    });
  }

  /// Detaches the controller and closes its document in the store.
  ///
  /// The latest controller state is synchronized first. If closing fails
  /// because of unsaved changes, the controller remains attached.
  Future<EditorDocument?> detachDocument(
    String path, {
    bool discardChanges = false,
  }) {
    return _runExclusive(() async {
      _ensureActive();

      final normalizedPath = normalizeWorkspacePath(path);
      _syncControllerDocument(normalizedPath);

      // Do not cancel the subscription until close succeeds. A dirty-close
      // failure must leave the document fully attached and editable.
      final closed = _openDocuments.close(
        normalizedPath,
        discardChanges: discardChanges,
      );

      final subscription = _subscriptions.remove(normalizedPath);
      _controllers.remove(normalizedPath);
      await subscription?.cancel();
      _scheduleAnalysis(immediate: true);

      return closed;
    });
  }

  /// Marks the currently open document as saved.
  Future<void> markDocumentSaved(String path) {
    return _runExclusive(() async {
      _ensureActive();
      final normalizedPath = normalizeWorkspacePath(path);
      _syncControllerDocument(normalizedPath);
      _openDocuments.markSaved(normalizedPath);
      _scheduleAnalysis(immediate: true);
    });
  }

  /// Captures the current workspace state and updates Analyzer.
  ///
  /// Returns the workspace-relative Dart paths affected by the update.
  Future<Set<String>> refreshSnapshot() {
    return _runExclusive(() async {
      _ensureActive();
      _synchronizeAttachedDocuments();

      final nextSnapshot = await WorkspaceSnapshot.capture(
        workspace: _workspace,
        openDocuments: openDocuments,
      );

      try {
        final affectedPaths = await _analysisService.updateWorkspace(
          nextSnapshot,
        );

        _snapshot = nextSnapshot;
        _scheduleAnalysis(
          immediate: true,
          affectedPaths: affectedPaths,
        );
        return affectedPaths;
      } catch (_) {
        if (identical(_contextManager.snapshot, nextSnapshot)) {
          _snapshot = nextSnapshot;
        }
        rethrow;
      }
    });
  }

  /// Analyzes one Dart file in the current workspace snapshot.
  Future<List<EditorDiagnostic>> analyzeFile(String absolutePath) {
    return _runExclusive(() async {
      _ensureActive();
      return _analysisService.analyzeFile(absolutePath);
    });
  }

  /// Analyzes all Dart files in the current workspace snapshot.
  Future<List<EditorDiagnostic>> analyzeWorkspace() {
    return _runExclusive(() async {
      _ensureActive();
      _synchronizeAttachedDocuments();

      final nextSnapshot = await WorkspaceSnapshot.capture(
        workspace: _workspace,
        openDocuments: openDocuments,
      );

      try {
        await _analysisService.updateWorkspace(nextSnapshot);
        _snapshot = nextSnapshot;
      } catch (_) {
        if (identical(_contextManager.snapshot, nextSnapshot)) {
          _snapshot = nextSnapshot;
        }
        rethrow;
      }

      final diagnostics = await _analysisService.analyzeWorkspace();
      final nextDiagnostics = <String, List<EditorDiagnostic>>{
        for (final path in nextSnapshot.contents.keys)
          if (p.extension(path) == '.dart') path: <EditorDiagnostic>[],
      };

      for (final diagnostic in diagnostics) {
        final path = diagnostic.filePath;
        if (path != null && nextDiagnostics.containsKey(path)) {
          nextDiagnostics[path]!.add(diagnostic);
        }
      }

      _diagnosticsByPath
        ..clear()
        ..addAll(nextDiagnostics);
      _publishDiagnostics();

      return _publishedDiagnostics;
    });
  }

  /// Releases the Analyzer resources owned by this session.
  Future<void> dispose() {
    return _disposeFuture ??= _runExclusive(() async {
      if (_disposed) return;

      _disposed = true;
      _analysisGeneration++;
      _analysisTimer?.cancel();
      _analysisTimer = null;

      final subscriptions = _subscriptions.values.toList();
      _subscriptions.clear();
      _controllers.clear();

      Object? cleanupError;
      StackTrace? cleanupStack;

      for (final subscription in subscriptions) {
        try {
          await subscription.cancel();
        } catch (error, stackTrace) {
          cleanupError ??= error;
          cleanupStack ??= stackTrace;
        }
      }

      try {
        await _contextManager.dispose();
      } catch (error, stackTrace) {
        cleanupError ??= error;
        cleanupStack ??= stackTrace;
      }

      try {
        await _diagnosticsController.close();
      } catch (error, stackTrace) {
        cleanupError ??= error;
        cleanupStack ??= stackTrace;
      }

      if (cleanupError != null) {
        Error.throwWithStackTrace(cleanupError, cleanupStack!);
      }
    });
  }
}
