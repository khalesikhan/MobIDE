import 'dart:typed_data';

import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import '../data/saf_workspace_gateway.dart';

class SafFileManagerRecoveryException implements Exception {
  const SafFileManagerRecoveryException({
    required this.operationError,
    required this.recoveryError,
  });

  final Object operationError;
  final Object recoveryError;

  @override
  String toString() =>
      'Operation failed: $operationError. '
      'Recovery also failed: $recoveryError.';
}

class SafFileManagerMoveResult {
  const SafFileManagerMoveResult({
    required this.movedEntries,
    required this.pathMappings,
    this.error,
    this.errors = const {},
  });

  final List<SafWorkspaceEntry> movedEntries;
  final Map<String, String> pathMappings;
  final Object? error;
  final Map<String, Object> errors;

  bool get isComplete => error == null && errors.isEmpty;
}

class SafFileManagerService {
  SafFileManagerService({
    required String rootUri,
    required SafFileManagerGateway gateway,
  })  : _rootUri = _validateRootUri(rootUri),
        _gateway = gateway; // ignore: prefer_initializing_formals

  final String _rootUri;
  final SafFileManagerGateway _gateway;

  static String _validateRootUri(String value) {
    final uri = Uri.tryParse(value);
    if (value.trim().isEmpty ||
        uri == null ||
        uri.scheme != 'content' ||
        uri.authority.isEmpty) {
      throw ArgumentError.value(
        value,
        'rootUri',
        'A valid Android content URI is required.',
      );
    }
    return value;
  }

  String _normalizeDirectoryPath(String path) {
    if (path.isEmpty) return '';
    return normalizeWorkspacePath(path);
  }

  String _validateName(String name) {
    final normalized = normalizeWorkspacePath(name);
    if (normalized.contains('/')) {
      throw ArgumentError.value(
        name,
        'name',
        'A file or directory name must be a single path segment.',
      );
    }
    return normalized;
  }

  SafWorkspaceEntry _withRelativePath(
    SafWorkspaceEntry entry,
    String relativePath,
  ) {
    return SafWorkspaceEntry(
      uri: entry.uri,
      name: entry.name,
      isDirectory: entry.isDirectory,
      relativePath: relativePath,
      length: entry.length,
      lastModified: entry.lastModified,
      mimeType: entry.mimeType,
    );
  }

  String _join(String parent, String name) =>
      parent.isEmpty ? name : '$parent/$name';

  Future<SafWorkspaceEntry> _resolve(String path) async {
    final normalized = normalizeWorkspacePath(path);
    final segments = normalized.split('/');
    var currentUri = _rootUri;
    var currentPath = '';
    SafWorkspaceEntry? current;

    for (final segment in segments) {
      if (current != null && !current.isDirectory) {
        throw StateError(
          'A path segment is not a directory: $currentPath',
        );
      }

      final children = await _gateway.listChildren(currentUri);
      SafWorkspaceEntry? match;

      for (final child in children) {
        if (child.name == segment) {
          match = child;
          break;
        }
      }

      if (match == null) {
        throw StateError('Workspace item not found: $normalized');
      }

      currentPath = _join(currentPath, segment);
      current = _withRelativePath(match, currentPath);
      currentUri = match.uri;
    }

    return current!;
  }

  Future<String> _resolveDirectoryUri(String path) async {
    final normalized = _normalizeDirectoryPath(path);
    if (normalized.isEmpty) return _rootUri;

    final entry = await _resolve(normalized);
    if (!entry.isDirectory) {
      throw StateError('Workspace path is not a directory: $normalized');
    }
    return entry.uri;
  }

  Future<void> _ensureNameAvailable(
    String directoryUri,
    String name,
  ) async {
    final children = await _gateway.listChildren(directoryUri);
    if (children.any((entry) => entry.name == name)) {
      throw StateError('An item with this name already exists: $name');
    }
  }

  void _preventCopyOrMoveIntoDescendant(
    SafWorkspaceEntry source,
    String sourcePath,
    String destinationPath,
  ) {
    if (source.isDirectory &&
        (destinationPath == sourcePath ||
            destinationPath.startsWith('$sourcePath/'))) {
      throw ArgumentError(
        'A directory cannot be copied or moved into itself or a descendant.',
      );
    }
  }

  Future<List<SafWorkspaceEntry>> listDirectory([
    String path = '',
  ]) async {
    final normalized = _normalizeDirectoryPath(path);
    final directoryUri = await _resolveDirectoryUri(normalized);
    final entries = await _gateway.listChildren(directoryUri);

    final result = entries.map((entry) {
      return _withRelativePath(
        entry,
        _join(normalized, entry.name),
      );
    }).toList()
      ..sort((a, b) {
        if (a.isDirectory != b.isDirectory) {
          return a.isDirectory ? -1 : 1;
        }
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    return List<SafWorkspaceEntry>.unmodifiable(result);
  }

  Future<SafWorkspaceEntry> getProperties(String path) {
    return _resolve(path);
  }

  Future<SafWorkspaceEntry> createDirectory(
    String parentPath,
    String name,
  ) async {
    final parent = _normalizeDirectoryPath(parentPath);
    final validName = _validateName(name);
    final parentUri = await _resolveDirectoryUri(parent);
    await _ensureNameAvailable(parentUri, validName);

    final entry = await _gateway.createDirectory(parentUri, validName);
    return _withRelativePath(entry, _join(parent, entry.name));
  }

  Future<SafWorkspaceEntry> createFile(
    String parentPath,
    String name, {
    String content = '',
  }) async {
    final parent = _normalizeDirectoryPath(parentPath);
    final validName = _validateName(name);
    final parentUri = await _resolveDirectoryUri(parent);
    await _ensureNameAvailable(parentUri, validName);

    final entry = await _gateway.createFile(
      parentUri,
      validName,
      content,
    );
    return _withRelativePath(entry, _join(parent, entry.name));
  }

  Future<SafWorkspaceEntry> createFileBytes(
    String parentPath,
    String name,
    Uint8List bytes, {
    String mimeType = 'application/octet-stream',
  }) async {
    final payload = Uint8List.fromList(bytes);
    final parent = _normalizeDirectoryPath(parentPath);
    final validName = _validateName(name);
    final parentUri = await _resolveDirectoryUri(parent);
    await _ensureNameAvailable(parentUri, validName);

    final entry = await _gateway.createFileBytes(
      parentUri,
      validName,
      payload,
      mimeType: mimeType,
    );
    return _withRelativePath(entry, _join(parent, entry.name));
  }

  Future<SafWorkspaceEntry> rename(
    String path,
    String newName, {
    void Function(Map<String, String> pathMappings)? validatePathMappings,
  }) async {
    final normalized = normalizeWorkspacePath(path);
    final validName = _validateName(newName);
    final source = await _resolve(normalized);

    final segments = normalized.split('/');
    final oldName = segments.removeLast();
    final parentPath = segments.join('/');

    if (oldName == validName) return source;

    final parentUri = await _resolveDirectoryUri(parentPath);
    await _ensureNameAvailable(parentUri, validName);

    final descendantPaths = <String>[];

    Future<void> collectDescendants(
      SafWorkspaceEntry directory,
      String oldDirectoryPath,
    ) async {
      for (final child in await _gateway.listChildren(directory.uri)) {
        final oldChildPath = _join(oldDirectoryPath, child.name);
        descendantPaths.add(oldChildPath);

        if (child.isDirectory) {
          await collectDescendants(child, oldChildPath);
        }
      }
    }

    if (source.isDirectory) {
      await collectDescendants(source, normalized);
    }

    final renamed = await _gateway.rename(source.uri, validName);
    final newRootPath = _join(parentPath, renamed.name);
    final mappings = <String, String>{normalized: newRootPath};

    for (final oldChildPath in descendantPaths) {
      mappings[oldChildPath] =
          '$newRootPath${oldChildPath.substring(normalized.length)}';
    }

    try {
      validatePathMappings?.call(Map.unmodifiable(mappings));
    } catch (error) {
      try {
        final rolledBack = await _gateway.rename(renamed.uri, oldName);
        if (rolledBack.name != oldName) {
          throw StateError(
            'Rename rollback returned an unexpected name: ${rolledBack.name}',
          );
        }
      } catch (recoveryError) {
        throw SafFileManagerRecoveryException(
          operationError: error,
          recoveryError: recoveryError,
        );
      }
      rethrow;
    }

    return _withRelativePath(renamed, newRootPath);
  }

  Future<SafWorkspaceEntry> copy(
    String sourcePath,
    String destinationDirectoryPath,
  ) async {
    final sourcePathNormalized = normalizeWorkspacePath(sourcePath);
    final destinationPath =
        _normalizeDirectoryPath(destinationDirectoryPath);
    final source = await _resolve(sourcePathNormalized);

    _preventCopyOrMoveIntoDescendant(
      source,
      sourcePathNormalized,
      destinationPath,
    );

    final destinationUri =
        await _resolveDirectoryUri(destinationPath);
    await _ensureNameAvailable(destinationUri, source.name);

    final copied = await _gateway.copy(source.uri, destinationUri);
    return _withRelativePath(
      copied,
      _join(destinationPath, copied.name),
    );
  }

  Future<SafWorkspaceEntry> copyAs(
    String sourcePath,
    String destinationDirectoryPath,
    String destinationName,
  ) async {
    final sourcePathNormalized = normalizeWorkspacePath(sourcePath);
    final destinationPath =
        _normalizeDirectoryPath(destinationDirectoryPath);
    final validName = _validateName(destinationName);
    final source = await _resolve(sourcePathNormalized);

    _preventCopyOrMoveIntoDescendant(
      source,
      sourcePathNormalized,
      destinationPath,
    );

    final destinationUri =
        await _resolveDirectoryUri(destinationPath);
    await _ensureNameAvailable(destinationUri, validName);

    final gateway = _gateway;
    if (gateway is! SafWorkspaceCopyWithNameGateway) {
      throw UnsupportedError(
        'This workspace does not support copying with a custom name.',
      );
    }

    final copyGateway = gateway as SafWorkspaceCopyWithNameGateway;
    final copied = await copyGateway.copyAs(
      source.uri,
      destinationUri,
      validName,
    );
    return _withRelativePath(
      copied,
      _join(destinationPath, copied.name),
    );
  }

  Future<Map<String, String>> _collectPathMappings(
    SafWorkspaceEntry source,
    String sourcePath,
    String destinationRootPath,
  ) async {
    final mappings = <String, String>{};

    Future<void> collect(
      SafWorkspaceEntry entry,
      String oldPath,
      String newPath,
    ) async {
      mappings[oldPath] = newPath;
      if (!entry.isDirectory) return;

      for (final child in await _gateway.listChildren(entry.uri)) {
        await collect(
          child,
          _join(oldPath, child.name),
          _join(newPath, child.name),
        );
      }
    }

    await collect(source, sourcePath, destinationRootPath);
    return mappings;
  }

  Future<SafWorkspaceEntry> _copyValidateDelete({
    required SafWorkspaceEntry source,
    required String sourcePath,
    required String destinationUri,
    required String destinationPath,
    void Function(Map<String, String> pathMappings)?
        validatePathMappings,
  }) async {
    final copied = await _gateway.copy(source.uri, destinationUri);
    final newRootPath = _join(destinationPath, copied.name);

    try {
      final mappings = await _collectPathMappings(
        copied,
        sourcePath,
        newRootPath,
      );

      validatePathMappings?.call(Map.unmodifiable(mappings));
    } catch (error) {
      try {
        await _gateway.delete(copied.uri);
      } catch (recoveryError) {
        throw SafFileManagerRecoveryException(
          operationError: error,
          recoveryError: recoveryError,
        );
      }
      rethrow;
    }

    try {
      await _gateway.delete(source.uri);
    } catch (error) {
      try {
        await _gateway.delete(copied.uri);
      } catch (recoveryError) {
        throw SafFileManagerRecoveryException(
          operationError: error,
          recoveryError: recoveryError,
        );
      }
      rethrow;
    }

    return _withRelativePath(copied, newRootPath);
  }

  Future<SafWorkspaceEntry> move(
    String sourcePath,
    String destinationDirectoryPath, {
    void Function(Map<String, String> pathMappings)?
        validatePathMappings,
  }) async {
    final normalizedSource = normalizeWorkspacePath(sourcePath);
    final normalizedDestination =
        _normalizeDirectoryPath(destinationDirectoryPath);
    final source = await _resolve(normalizedSource);

    _preventCopyOrMoveIntoDescendant(
      source,
      normalizedSource,
      normalizedDestination,
    );

    final sourceSegments = normalizedSource.split('/');
    sourceSegments.removeLast();
    final sourceParentPath = sourceSegments.join('/');

    if (sourceParentPath == normalizedDestination) {
      return source;
    }

    final destinationUri =
        await _resolveDirectoryUri(normalizedDestination);
    await _ensureNameAvailable(destinationUri, source.name);

    return _copyValidateDelete(
      source: source,
      sourcePath: normalizedSource,
      destinationUri: destinationUri,
      destinationPath: normalizedDestination,
      validatePathMappings: validatePathMappings,
    );
  }

  Future<SafFileManagerMoveResult> moveMany(
    Iterable<String> sourcePaths,
    String destinationDirectoryPath, {
    void Function(Map<String, String> pathMappings)? validatePathMappings,
  }) async {
    final destination =
        _normalizeDirectoryPath(destinationDirectoryPath);
    final destinationUri = await _resolveDirectoryUri(destination);

    final sources = <String>[];
    final seen = <String>{};
    for (final path in sourcePaths) {
      final normalized = normalizeWorkspacePath(path);
      if (!seen.add(normalized)) {
        throw ArgumentError('Duplicate source path: $normalized');
      }
      sources.add(normalized);
    }

    final remaining = <String>{...sources};
    final orderedSources = <String>[];

    while (remaining.isNotEmpty) {
      String? next;
      for (final candidate in sources) {
        if (!remaining.contains(candidate)) continue;
        final hasPendingAncestor = remaining.any(
          (other) =>
              other != candidate && candidate.startsWith('$other/'),
        );
        if (!hasPendingAncestor) {
          next = candidate;
          break;
        }
      }

      if (next == null) {
        throw StateError('Unable to order selected workspace paths.');
      }

      orderedSources.add(next);
      remaining.remove(next);
    }

    final movedEntries = <SafWorkspaceEntry>[];
    final pathMappings = <String, String>{};
    final errors = <String, Object>{};
    final coveredPaths = <String>[];
    final targetNames = <String>{};
    final occupiedNames = <String>{};

    try {
      final children = await _gateway.listChildren(destinationUri);
      occupiedNames.addAll(children.map((entry) => entry.name));
    } catch (error) {
      for (final path in orderedSources) {
        errors[path] = error;
      }
      return SafFileManagerMoveResult(
        movedEntries: List.unmodifiable(movedEntries),
        pathMappings: Map.unmodifiable(pathMappings),
        error: error,
        errors: Map.unmodifiable(errors),
      );
    }

    for (final path in orderedSources) {
      if (coveredPaths.any((parent) => path.startsWith('$parent/'))) {
        continue;
      }

      String? reservedTargetName;
      try {
        final source = await _resolve(path);
        _preventCopyOrMoveIntoDescendant(source, path, destination);

        final segments = path.split('/');
        final sourceName = segments.removeLast();
        final sourceParent = segments.join('/');

        if (sourceParent == destination) continue;

        if (occupiedNames.contains(sourceName) ||
            targetNames.contains(sourceName)) {
          throw StateError(
            'An item with this name already exists in the destination: '
            '$sourceName',
          );
        }
        targetNames.add(sourceName);
        reservedTargetName = sourceName;

        Map<String, String> validatedMappings = const {};
        final moved = await _copyValidateDelete(
          source: source,
          sourcePath: path,
          destinationUri: destinationUri,
          destinationPath: destination,
          validatePathMappings: (mappings) {
            validatedMappings = Map.unmodifiable(mappings);
            validatePathMappings?.call(mappings);
          },
        );

        movedEntries.add(moved);
        pathMappings.addAll(validatedMappings);
        occupiedNames.add(moved.name);
        reservedTargetName = null;
        if (source.isDirectory) {
          coveredPaths.add(path);
        }
      } catch (error) {
        if (reservedTargetName != null) {
          targetNames.remove(reservedTargetName);
        }
        errors[path] = error;
      }
    }

    return SafFileManagerMoveResult(
      movedEntries: List.unmodifiable(movedEntries),
      pathMappings: Map.unmodifiable(pathMappings),
      error: errors.isEmpty ? null : errors.values.first,
      errors: Map.unmodifiable(errors),
    );
  }

  Future<void> delete(String path) async {
    final normalized = normalizeWorkspacePath(path);
    final entry = await _resolve(normalized);
    await _gateway.delete(entry.uri);
  }

  /// Deletes the resolved entry and returns the exact URI that was deleted.
  Future<String> deleteAndGetUri(String path) async {
    final normalized = normalizeWorkspacePath(path);
    final entry = await _resolve(normalized);
    await _gateway.delete(entry.uri);
    return entry.uri;
  }
}
