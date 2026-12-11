import 'dart:typed_data';

import 'package:analyzer/file_system/file_system.dart' as fs;
import 'package:analyzer/file_system/memory_file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:path/path.dart' as p;

import 'workspace_snapshot.dart';

/// Provides an immutable workspace snapshot and physical external resources
/// through one Analyzer ResourceProvider.
class WorkspaceResourceProvider implements fs.ResourceProvider {
  WorkspaceResourceProvider({
    required WorkspaceSnapshot snapshot,
    fs.ResourceProvider? physicalProvider,
  })  : rootPath = _validateRootPath(snapshot.rootPath),
        _physicalProvider =
            physicalProvider ?? PhysicalResourceProvider.INSTANCE,
        _memoryProvider = MemoryResourceProvider(context: p.context) {
    _snapshot = snapshot;
    _populateSnapshot(snapshot);
  }

  final fs.ResourceProvider _physicalProvider;
  final MemoryResourceProvider _memoryProvider;
  final String rootPath;
  late WorkspaceSnapshot _snapshot;
  bool _disposed = false;

  WorkspaceSnapshot get snapshot => _snapshot;

  @override
  p.Context get pathContext => p.context;

  static String _validateRootPath(String path) {
    if (path.trim().isEmpty || !p.context.isAbsolute(path)) {
      throw ArgumentError.value(
        path,
        'rootPath',
        'Workspace root path must be absolute.',
      );
    }
    if (p.context.normalize(path) != path) {
      throw ArgumentError.value(
        path,
        'rootPath',
        'Workspace root path must be normalized.',
      );
    }
    return path;
  }

  void _ensureActive() {
    if (_disposed) {
      throw StateError('WorkspaceResourceProvider has been disposed.');
    }
  }

  void _validatePath(String path) {
    _ensureActive();
    if (!pathContext.isAbsolute(path) ||
        pathContext.normalize(path) != path) {
      throw ArgumentError.value(
        path,
        'path',
        'Path must be absolute and normalized.',
      );
    }
  }

  bool _isWorkspacePath(String path) =>
      path == rootPath || pathContext.isWithin(rootPath, path);

  bool _isVirtualAncestor(String path) =>
      pathContext.isWithin(path, rootPath);

  bool _isVirtualPath(String path) =>
      _isWorkspacePath(path) || _isVirtualAncestor(path);

  fs.ResourceProvider _providerFor(
    String path, {
    bool asFolder = false,
  }) =>
      (_isWorkspacePath(path) ||
              (asFolder && _isVirtualAncestor(path)))
          ? _memoryProvider
          : _physicalProvider;

  String _routeExternalPath(String path, fs.Resource resource) {
    if (_isWorkspacePath(path) || !resource.exists) {
      return path;
    }

    final resolved = resource.resolveSymbolicLinksSync();
    _validatePath(resolved.path);

    return _isWorkspacePath(resolved.path) ? resolved.path : path;
  }

  void _populateSnapshot(WorkspaceSnapshot snapshot) {
    final folders = <String>{};
    var current = rootPath;

    // Create every ancestor of the workspace root in the memory provider.
    while (true) {
      folders.add(current);
      final parent = pathContext.dirname(current);
      if (parent == current) break;
      current = parent;
    }

    for (final folder in folders.toList().reversed) {
      if (folder != pathContext.dirname(folder)) {
        _memoryProvider.newFolder(folder);
      }
    }

    for (final entry in snapshot.contents.entries) {
      final segments = entry.key.split('/');
      current = rootPath;

      for (final segment in segments.take(segments.length - 1)) {
        current = pathContext.join(current, segment);
        if (folders.add(current)) {
          _memoryProvider.newFolder(current);
        }
      }

      final filePath = pathContext.joinAll([rootPath, ...segments]);
      _memoryProvider.newFile(filePath, entry.value);
    }
  }

  fs.Resource _wrap(fs.Resource resource) {
    final routedPath = _routeExternalPath(resource.path, resource);

    if (routedPath != resource.path) {
      final routedProvider = _providerFor(
        routedPath,
        asFolder: resource is fs.Folder,
      );

      if (resource is fs.File) {
        return _WorkspaceFile(this, routedProvider.getFile(routedPath));
      }
      if (resource is fs.Folder) {
        return _WorkspaceFolder(this, routedProvider.getFolder(routedPath));
      }
    }

    if (resource is fs.File) {
      return _WorkspaceFile(this, resource);
    }
    if (resource is fs.Folder) {
      return _WorkspaceFolder(this, resource);
    }
    throw StateError(
      'Unsupported Analyzer resource: ${resource.runtimeType}',
    );
  }

  @override
  fs.File getFile(String path) {
    _validatePath(path);
    return _wrap(_providerFor(path).getFile(path)) as fs.File;
  }

  @override
  fs.Folder getFolder(String path) {
    _validatePath(path);
    return _wrap(
      _providerFor(path, asFolder: true).getFolder(path),
    ) as fs.Folder;
  }

  @override
  fs.Link getLink(String path) {
    _validatePath(path);
    return _WorkspaceLink(
      _providerFor(path).getLink(path),
      readOnly: _isVirtualPath(path),
    );
  }

  @override
  fs.Resource getResource(String path) {
    _validatePath(path);
    return _wrap(
      (_isVirtualPath(path) ? _memoryProvider : _physicalProvider)
          .getResource(path),
    );
  }

  @override
  fs.Folder? getStateLocation(String pluginId) {
    _ensureActive();
    final folder = _physicalProvider.getStateLocation(pluginId);
    return folder == null ? null : _WorkspaceFolder(this, folder);
  }

  /// Updates the internal workspace snapshot without exposing write access.
  ///
  /// Returns the relative paths of added, changed, and removed files.
  Set<String> updateSnapshot(WorkspaceSnapshot snapshot) {
    _ensureActive();

    if (snapshot.workspaceId != _snapshot.workspaceId) {
      throw ArgumentError.value(
        snapshot.workspaceId,
        'snapshot.workspaceId',
        'Workspace identity cannot change.',
      );
    }

    if (snapshot.rootPath != rootPath) {
      throw ArgumentError.value(
        snapshot.rootPath,
        'snapshot.rootPath',
        'Workspace root path cannot change.',
      );
    }

    final previous = _snapshot.contents;
    final next = snapshot.contents;

    final removed = previous.keys
        .where((path) => !next.containsKey(path))
        .toList()
      ..sort((a, b) => b.length.compareTo(a.length));

    final added = next.keys
        .where((path) => !previous.containsKey(path))
        .toList()
      ..sort();

    final changed = next.keys
        .where(
          (path) =>
              previous.containsKey(path) &&
              previous[path] != next[path],
        )
        .toList()
      ..sort();

    for (final relativePath in removed) {
      _memoryProvider.deleteFile(_absolutePath(relativePath));
      _removeEmptyParentFolders(relativePath);
    }

    for (final relativePath in changed) {
      _memoryProvider.modifyFile(
        _absolutePath(relativePath),
        next[relativePath]!,
      );
    }

    for (final relativePath in added) {
      _ensureParentFolders(relativePath);
      _memoryProvider.newFile(
        _absolutePath(relativePath),
        next[relativePath]!,
      );
    }

    _snapshot = snapshot;

    final updatedPaths = <String>{
      ...removed,
      ...changed,
      ...added,
    }.toList()
      ..sort();

    return Set<String>.unmodifiable(updatedPaths);
  }

  String _absolutePath(String relativePath) {
    return pathContext.joinAll([
      rootPath,
      ...relativePath.split('/'),
    ]);
  }

  void _ensureParentFolders(String relativePath) {
    final segments = relativePath.split('/');
    var current = rootPath;

    for (final segment in segments.take(segments.length - 1)) {
      current = pathContext.join(current, segment);

      final folder = _memoryProvider.getFolder(current);
      if (!folder.exists) {
        _memoryProvider.newFolder(current);
      }
    }
  }

  void _removeEmptyParentFolders(String relativePath) {
    var current = pathContext.dirname(_absolutePath(relativePath));

    while (current != rootPath &&
        pathContext.isWithin(rootPath, current)) {
      final folder = _memoryProvider.getFolder(current);

      if (!folder.exists || folder.getChildren().isNotEmpty) {
        break;
      }

      folder.delete();
      current = pathContext.dirname(current);
    }
  }

  /// Prevents further resource lookups through this provider.
  void dispose() {
    _disposed = true;
  }
}

abstract class _WorkspaceResource implements fs.Resource {
  _WorkspaceResource(this.owner, this.delegate);

  final WorkspaceResourceProvider owner;
  final fs.Resource delegate;

  @override
  fs.ResourceProvider get provider => owner;

  @override
  bool get exists => delegate.exists;

  @override
  String get path => delegate.path;

  @override
  String get shortName => delegate.shortName;

  @override
  fs.Folder get parent =>
      owner.getFolder(owner.pathContext.dirname(path));

  void _ensureWritable() {
    if (owner._isVirtualPath(path)) {
      throw UnsupportedError(
        'Workspace snapshot resources are read-only.',
      );
    }
  }

  fs.Folder _destinationFolder(fs.Folder parentFolder) {
    owner._validatePath(parentFolder.path);

    if (!identical(parentFolder.provider, owner)) {
      throw ArgumentError.value(
        parentFolder,
        'parentFolder',
        'Destination folder must belong to this resource provider.',
      );
    }

    if (owner._isVirtualPath(parentFolder.path)) {
      throw UnsupportedError(
        'Cannot copy resources into a read-only workspace snapshot.',
      );
    }

    return owner._providerFor(parentFolder.path).getFolder(parentFolder.path);
  }

  @override
  fs.Resource copyTo(fs.Folder parentFolder) {
    final destination = _destinationFolder(parentFolder);
    return owner._wrap(delegate.copyTo(destination));
  }

  @override
  void delete() {
    _ensureWritable();
    delegate.delete();
  }

  @override
  bool isOrContains(String path) => delegate.isOrContains(path);

  @override
  fs.Resource resolveSymbolicLinksSync() {
    final resolved = delegate.resolveSymbolicLinksSync();
    owner._validatePath(resolved.path);
    return owner.getResource(resolved.path);
  }

  @override
  Uri toUri() => delegate.toUri();

  @override
  fs.ResourceWatcher watch() => delegate.watch();
}

class _WorkspaceFile extends _WorkspaceResource implements fs.File {
  _WorkspaceFile(super.owner, fs.File super.delegate);

  fs.File get file => delegate as fs.File;

  @override
  int get lengthSync => file.lengthSync;

  @override
  int get modificationStamp => file.modificationStamp;

  @override
  Uint8List readAsBytesSync() => file.readAsBytesSync();

  @override
  String readAsStringSync() => file.readAsStringSync();

  @override
  fs.File copyTo(fs.Folder parentFolder) {
    final destination = _destinationFolder(parentFolder);
    return owner._wrap(file.copyTo(destination)) as fs.File;
  }

  @override
  fs.File renameSync(String newPath) {
    _ensureWritable();
    owner._validatePath(newPath);
    if (owner._isVirtualPath(newPath)) {
      throw UnsupportedError(
        'Cannot rename a resource into a read-only workspace snapshot.',
      );
    }
    return owner._wrap(file.renameSync(newPath)) as fs.File;
  }

  @override
  void writeAsBytesSync(List<int> bytes) {
    _ensureWritable();
    file.writeAsBytesSync(bytes);
  }

  @override
  void writeAsStringSync(String content) {
    _ensureWritable();
    file.writeAsStringSync(content);
  }
}

class _WorkspaceFolder extends _WorkspaceResource implements fs.Folder {
  _WorkspaceFolder(super.owner, fs.Folder super.delegate);

  fs.Folder get folder => delegate as fs.Folder;

  @override
  bool get isRoot => folder.isRoot;

  String _canonicalizeChildPath(String relPath) {
    final childPath = folder.canonicalizePath(relPath);
    owner._validatePath(childPath);

    if (owner._isWorkspacePath(path) &&
        !owner._isWorkspacePath(childPath)) {
      throw ArgumentError.value(
        relPath,
        'relPath',
        'Cannot traverse outside the virtual workspace boundary.',
      );
    }

    return childPath;
  }

  @override
  String canonicalizePath(String path) =>
      _canonicalizeChildPath(path);

  @override
  bool contains(String path) {
    owner._validatePath(path);
    return folder.contains(path);
  }

  @override
  void create() {
    _ensureWritable();
    folder.create();
  }

  @override
  fs.Resource getChild(String relPath) {
    final childPath = canonicalizePath(relPath);
    if (owner._isVirtualAncestor(path) &&
        !owner._isWorkspacePath(childPath)) {
      throw ArgumentError.value(
        relPath,
        'relPath',
        'A virtual ancestor cannot expose resources outside the workspace.',
      );
    }
    return owner.getResource(childPath);
  }

  @override
  fs.File getChildAssumingFile(String relPath) {
    final childPath = canonicalizePath(relPath);
    if (owner._isVirtualAncestor(path) &&
        !owner._isWorkspacePath(childPath)) {
      return _WorkspaceFile(
        owner,
        owner._memoryProvider.getFile(childPath),
      );
    }
    return owner.getFile(childPath);
  }

  @override
  fs.Folder getChildAssumingFolder(String relPath) {
    final childPath = canonicalizePath(relPath);
    if (owner._isVirtualAncestor(path) &&
        !owner._isWorkspacePath(childPath)) {
      return _WorkspaceFolder(
        owner,
        owner._memoryProvider.getFolder(childPath),
      );
    }
    return owner.getFolder(childPath);
  }

  @override
  List<fs.Resource> getChildren() =>
      List<fs.Resource>.unmodifiable(
        folder.getChildren().map(owner._wrap),
      );

  @override
  fs.Folder copyTo(fs.Folder parentFolder) {
    final destination = _destinationFolder(parentFolder);
    return owner._wrap(folder.copyTo(destination)) as fs.Folder;
  }
}

class _WorkspaceLink implements fs.Link {
  _WorkspaceLink(this.delegate, {required this.readOnly});

  final fs.Link delegate;
  final bool readOnly;

  @override
  bool get exists => delegate.exists;

  @override
  void create(String target) {
    if (readOnly) {
      throw UnsupportedError(
        'Workspace snapshot resources are read-only.',
      );
    }
    delegate.create(target);
  }
}
