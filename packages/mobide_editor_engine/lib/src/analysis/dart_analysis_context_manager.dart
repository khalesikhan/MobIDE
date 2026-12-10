import 'package:analyzer/dart/analysis/analysis_context.dart';
import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:path/path.dart' as p;

import '../workspace/workspace_resource_provider.dart';
import '../workspace/workspace_snapshot.dart';
import 'analysis_configuration.dart';

/// Owns the Analyzer contexts and the resource provider for one snapshot.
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
    required this.snapshot,
    required this.configuration,
    required WorkspaceResourceProvider resourceProvider,
    required AnalysisContextCollection collection,
  })  : _resourceProvider = resourceProvider,
        _collection = collection;

  final WorkspaceSnapshot snapshot;
  final AnalysisConfiguration configuration;

  final WorkspaceResourceProvider _resourceProvider;
  final AnalysisContextCollection _collection;

  bool _disposed = false;

  /// Returns the analysis context for a file in the captured workspace.
  AnalysisContext contextFor(String absolutePath) {
    _ensureActive();

    if (!p.context.isAbsolute(absolutePath) ||
        p.context.normalize(absolutePath) != absolutePath ||
        !p.context.isWithin(configuration.workspaceRoot, absolutePath)) {
      throw ArgumentError.value(
        absolutePath,
        'absolutePath',
        'Path must be a normalized file path inside the workspace.',
      );
    }

    final relativePath = p.context.relative(
      absolutePath,
      from: configuration.workspaceRoot,
    );

    if (!snapshot.containsFile(relativePath)) {
      throw ArgumentError.value(
        absolutePath,
        'absolutePath',
        'File is not present in the workspace snapshot.',
      );
    }

    return _collection.contextFor(absolutePath);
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
