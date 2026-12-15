import 'package:analyzer/dart/analysis/analysis_context.dart';
import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:path/path.dart' as p;

import '../workspace/workspace_resource_provider.dart';
import '../workspace/workspace_snapshot.dart';
import 'analysis_configuration.dart';

/// Owns Analyzer contexts and the resource provider for one workspace.
class DartAnalysisContextManager {
  factory DartAnalysisContextManager({
    required WorkspaceSnapshot snapshot,
    required AnalysisConfiguration configuration,
  }) {
    if (snapshot.rootPath != configuration.workspaceRoot) {
      throw ArgumentError(
        'The configuration workspace root must match the snapshot root.',
      );
    }

    final resourceProvider = WorkspaceResourceProvider(
      snapshot: snapshot,
    );

    try {
      final collection = AnalysisContextCollection(
        includedPaths: [configuration.workspaceRoot],
        resourceProvider: resourceProvider,
        sdkPath: configuration.sdkPath,
      );

      return DartAnalysisContextManager._(
        snapshot: snapshot,
        configuration: configuration,
        resourceProvider: resourceProvider,
        collection: collection,
      );
    } catch (_) {
      resourceProvider.dispose();
      rethrow;
    }
  }

  DartAnalysisContextManager._({
    required WorkspaceSnapshot snapshot,
    required this.configuration,
    required WorkspaceResourceProvider resourceProvider,
    required AnalysisContextCollection collection,
  })  : _snapshot = snapshot,
        _resourceProvider = resourceProvider,
        _collection = collection;

  WorkspaceSnapshot _snapshot;

  WorkspaceSnapshot get snapshot => _snapshot;

  final AnalysisConfiguration configuration;
  final WorkspaceResourceProvider _resourceProvider;
  final AnalysisContextCollection _collection;

  bool _disposed = false;

  final Set<String> _pendingDartPaths = <String>{};
  final Set<String> _pendingAffectedPaths = <String>{};

  /// Returns the analysis context for a file in the current workspace.
  AnalysisContext contextFor(String absolutePath) {
    _ensureActive();
    _validateAbsolutePath(absolutePath);

    final relativePath = p.relative(
      absolutePath,
      from: configuration.workspaceRoot,
    );

    if (!_snapshot.containsFile(relativePath)) {
      throw ArgumentError.value(
        absolutePath,
        'absolutePath',
        'File is not present in the workspace snapshot.',
      );
    }

    return _collection.contextFor(absolutePath);
  }

  /// Updates the workspace snapshot and notifies Analyzer about file changes.
  ///
  /// Returns workspace-relative paths that should be analyzed again.
  /// Directly changed paths are always included. Analyzer-reported affected
  /// paths are included when they belong to this workspace.
  Future<Set<String>> updateSnapshot(
    WorkspaceSnapshot snapshot,
  ) async {
    _ensureActive();

    if (snapshot.workspaceId != _snapshot.workspaceId) {
      throw ArgumentError.value(
        snapshot.workspaceId,
        'snapshot.workspaceId',
        'Workspace identity cannot change.',
      );
    }

    if (snapshot.rootPath != configuration.workspaceRoot) {
      throw ArgumentError.value(
        snapshot.rootPath,
        'snapshot.rootPath',
        'Workspace root path cannot change.',
      );
    }

    final updatedPaths = _resourceProvider.updateSnapshot(snapshot);
    _snapshot = snapshot;

    _pendingDartPaths.addAll(
      updatedPaths.where((path) => p.extension(path) == '.dart'),
    );

    return synchronizePendingChanges();
  }

  /// Retries Analyzer notifications that did not complete successfully.
  ///
  /// Pending paths are retained if any context fails, allowing the same
  /// workspace snapshot to be retried safely.
  Future<Set<String>> synchronizePendingChanges() async {
    _ensureActive();

    if (_pendingDartPaths.isEmpty) {
      final completedPaths = Set<String>.unmodifiable(
        _pendingAffectedPaths,
      );
      _pendingAffectedPaths.clear();
      return completedPaths;
    }

    final pendingPaths = Set<String>.of(_pendingDartPaths);
    _pendingAffectedPaths.addAll(pendingPaths);

    final contexts = <AnalysisContext>{};

    for (final relativePath in pendingPaths) {
      final absolutePath = p.join(
        configuration.workspaceRoot,
        relativePath,
      );

      final context = _collection.contextFor(absolutePath);
      context.changeFile(absolutePath);
      contexts.add(context);
    }

    for (final context in contexts) {
      final analyzerAffectedPaths =
          await context.applyPendingFileChanges();

      for (final absolutePath in analyzerAffectedPaths) {
        if (!_isWorkspacePath(absolutePath) ||
            p.extension(absolutePath) != '.dart') {
          continue;
        }

        _pendingAffectedPaths.add(
          p.relative(
            absolutePath,
            from: configuration.workspaceRoot,
          ),
        );
      }
    }

    _pendingDartPaths.removeAll(pendingPaths);

    final completedPaths = Set<String>.unmodifiable(
      _pendingAffectedPaths,
    );
    _pendingAffectedPaths.clear();

    return completedPaths;

  }

  void _validateAbsolutePath(String absolutePath) {
    if (!p.context.isAbsolute(absolutePath) ||
        p.context.normalize(absolutePath) != absolutePath ||
        !p.context.isWithin(
          configuration.workspaceRoot,
          absolutePath,
        )) {
      throw ArgumentError.value(
        absolutePath,
        'absolutePath',
        'Path must be a normalized file path inside the workspace.',
      );
    }
  }

  bool _isWorkspacePath(String absolutePath) {
    return p.context.isAbsolute(absolutePath) &&
        p.context.normalize(absolutePath) == absolutePath &&
        p.context.isWithin(
          configuration.workspaceRoot,
          absolutePath,
        );
  }

  void _ensureActive() {
    if (_disposed) {
      throw StateError(
        'DartAnalysisContextManager has been disposed.',
      );
    }
  }

  /// Releases Analyzer resources before disposing the resource provider.
  Future<void> dispose() async {
    if (_disposed) return;

    _disposed = true;

    try {
      await _collection.dispose();
    } finally {
      _resourceProvider.dispose();
    }
  }
}
