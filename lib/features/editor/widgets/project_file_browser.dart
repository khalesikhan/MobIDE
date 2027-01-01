import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../application/editor_file_operations.dart';
import '../utils/project_file_support.dart';

class ProjectFileBrowser extends StatefulWidget {
  const ProjectFileBrowser({
    super.key,
    required this.files,
    required this.activePath,
    required this.dirtyPaths,
    required this.onFileSelected,
    this.rootName = '',
    this.expandedFolders = const {},
    this.rootExpanded = false,
    this.onExpandedFoldersChanged,
    this.onRootExpandedChanged,
    this.loadDirectory,
    this.refreshToken = 0,
    this.selectedPath,
    this.onNodeSelected,
    this.onNodeLongPress,
    this.destinationSelection = false,
    this.destinationPath,
    this.onDestinationSelected,
    this.multiSelectionMode = false,
    this.multiSelectedPaths = const {},
    this.onMultiSelectionToggle,
  });

  final List<WorkspaceFile> files;
  final String? activePath;
  final Set<String> dirtyPaths;
  final ValueChanged<String> onFileSelected;
  final String rootName;
  final Set<String> expandedFolders;
  final bool rootExpanded;
  final ValueChanged<Set<String>>? onExpandedFoldersChanged;
  final ValueChanged<bool>? onRootExpandedChanged;
  final Future<List<EditorFileEntry>> Function(String path)? loadDirectory;
  final int refreshToken;
  final String? selectedPath;
  final void Function(String path, bool isDirectory)? onNodeSelected;
  final void Function(String path, bool isDirectory)? onNodeLongPress;
  final bool destinationSelection;
  final String? destinationPath;
  final ValueChanged<String>? onDestinationSelected;
  final bool multiSelectionMode;
  final Set<String> multiSelectedPaths;
  final ValueChanged<String>? onMultiSelectionToggle;

  @override
  State<ProjectFileBrowser> createState() => _ProjectFileBrowserState();
}

class _ProjectFileBrowserState extends State<ProjectFileBrowser> {
  final Set<String> _expandedFolders = {};
  final Set<String> _knownFolderPaths = {};
  bool _rootExpanded = false;
  final _TreeNode _root = _TreeNode(name: '', path: '', isDirectory: true);

  int _loadGeneration = 0;

  bool get _usesLazyLoading => widget.loadDirectory != null;

  @override
  void initState() {
    super.initState();
    _expandedFolders.addAll(widget.expandedFolders);
    _rootExpanded = widget.rootExpanded;
    if (_usesLazyLoading) {
      unawaited(_reloadRoot());
    } else {
      _syncFolders(_buildLegacyTree());
    }
  }

  @override
  void didUpdateWidget(covariant ProjectFileBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (!_samePaths(oldWidget.expandedFolders, widget.expandedFolders)) {
      _expandedFolders
        ..clear()
        ..addAll(widget.expandedFolders);
    }
    if (oldWidget.rootExpanded != widget.rootExpanded) {
      _rootExpanded = widget.rootExpanded;
    }

    if (widget.loadDirectory != null &&
        (oldWidget.loadDirectory == null ||
            oldWidget.refreshToken != widget.refreshToken)) {
      unawaited(_reloadRoot());
      return;
    }

    if (!_usesLazyLoading) {
      _syncFolders(_buildLegacyTree());
    }
  }

  TextDirection _fileNameTextDirection(BuildContext context) {
    return Localizations.localeOf(context).languageCode == 'fa'
        ? TextDirection.rtl
        : TextDirection.ltr;
  }

  bool _samePaths(Set<String> first, Set<String> second) {
    return first.length == second.length && first.containsAll(second);
  }

  Future<void> _reloadRoot() async {
    final loader = widget.loadDirectory;
    if (loader == null) return;

    final generation = ++_loadGeneration;
    final expandedPathSet = <String>{..._expandedFolders};
    final destinationFolderPaths = <String>{};
    var destinationPath = widget.destinationPath;
    while (destinationPath != null && destinationPath.isNotEmpty) {
      destinationFolderPaths.add(destinationPath);
      final separator = destinationPath.lastIndexOf('/');
      if (separator < 0) break;
      destinationPath = destinationPath.substring(0, separator);
    }
    expandedPathSet.addAll(destinationFolderPaths);
    _expandedFolders.addAll(destinationFolderPaths);
    final expandedPaths = expandedPathSet.toList()
      ..sort((a, b) => a.length.compareTo(b.length));

    setState(() {
      _root.children.clear();
      _root.loading = true;
      _root.loaded = false;
      _root.error = null;
    });

    try {
      final entries = await loader('');
      if (!mounted || generation != _loadGeneration) return;

      setState(() {
        _populateDirectory(_root, entries);
        _root.loading = false;
        _root.loaded = true;
      });

      for (final path in expandedPaths) {
        if (!mounted || generation != _loadGeneration) return;
        final node = _findNode(path);
        if (node != null && node.isDirectory) {
          await _loadDirectory(node, force: true, generation: generation);
        }
      }
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _root.loading = false;
        _root.error = error.toString();
      });
    }
  }

  Future<void> _loadDirectory(
    _TreeNode node, {
    bool force = false,
    int? generation,
  }) async {
    final loader = widget.loadDirectory;
    if (loader == null || node.loading || (node.loaded && !force)) return;

    final activeGeneration = generation ?? _loadGeneration;

    setState(() {
      node.loading = true;
      node.error = null;
    });

    try {
      final entries = await loader(node.path);
      if (!mounted || activeGeneration != _loadGeneration) return;

      setState(() {
        _populateDirectory(node, entries);
        node.loading = false;
        node.loaded = true;
        node.error = null;
      });
    } catch (error) {
      if (!mounted || activeGeneration != _loadGeneration) return;
      setState(() {
        node.loading = false;
        node.error = error.toString();
      });
    }
  }

  void _populateDirectory(
    _TreeNode parent,
    List<EditorFileEntry> entries,
  ) {
    parent.children.clear();

    final sortedEntries = [...entries]
      ..sort((a, b) {
        if (a.isDirectory != b.isDirectory) {
          return a.isDirectory ? -1 : 1;
        }
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    for (final entry in sortedEntries) {
      final node = _TreeNode(
        name: entry.name,
        path: entry.path,
        isDirectory: entry.isDirectory,
      );
      node.loaded = false;
      parent.children[entry.name] = node;
    }
  }

  _TreeNode? _findNode(String path) {
    if (path.isEmpty) return _root;

    var current = _root;
    for (final segment in path.split('/')) {
      final next = current.children[segment];
      if (next == null) return null;
      current = next;
    }
    return current;
  }

  void _syncFolders(_TreeNode root) {
    final currentFolderPaths = <String>{};

    void visit(_TreeNode node) {
      if (!node.isDirectory) return;

      currentFolderPaths.add(node.path);
      for (final child in node.children.values) {
        visit(child);
      }
    }

    visit(root);

    for (final path in currentFolderPaths) {
      if (!_knownFolderPaths.contains(path)) {
        _expandedFolders.add(path);
      }
    }

    _expandedFolders.removeWhere(
      (path) => !currentFolderPaths.contains(path),
    );

    _knownFolderPaths
      ..clear()
      ..addAll(currentFolderPaths);
  }

  _TreeNode _buildLegacyTree() {
    final root = _TreeNode(name: '', path: '', isDirectory: true);
    final sortedFiles = [...widget.files]
      ..sort((a, b) => a.path.compareTo(b.path));

    for (final file in sortedFiles) {
      final segments = file.path.split('/')
        ..removeWhere((segment) => segment.isEmpty);

      var current = root;
      var currentPath = '';

      for (var index = 0; index < segments.length; index++) {
        final segment = segments[index];
        currentPath =
            currentPath.isEmpty ? segment : '$currentPath/$segment';

        current = current.children.putIfAbsent(
          segment,
          () => _TreeNode(
            name: segment,
            path: currentPath,
            isDirectory: index < segments.length - 1,
          ),
        );

        if (index < segments.length - 1) {
          current.isDirectory = true;
        } else {
          current.file = file;
        }
      }
    }

    return root;
  }

  List<_ExplorerEntry> _visibleEntries(_TreeNode root) {
    final result = <_ExplorerEntry>[];

    void visit(_TreeNode parent, int depth) {
      final children = parent.children.values.toList()
        ..sort((a, b) {
          if (a.isDirectory != b.isDirectory) {
            return a.isDirectory ? -1 : 1;
          }
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });

      for (final node in children) {
        result.add(_ExplorerEntry(node: node, depth: depth));

        if (node.isDirectory &&
            _expandedFolders.contains(node.path) &&
            (!_usesLazyLoading || node.loaded)) {
          visit(node, depth + 1);
        }
      }
    }

    visit(root, 0);
    return result;
  }

  IconData _iconFor(String path) {
    final fileName = path.split('/').last;
    final dotIndex = fileName.lastIndexOf('.');
    final extension = dotIndex >= 0
        ? fileName.substring(dotIndex + 1).toLowerCase()
        : '';

    return switch (extension) {
      'dart' => Icons.flutter_dash_rounded,
      'html' || 'htm' => Icons.html_rounded,
      'css' => Icons.css_rounded,
      'js' || 'jsx' || 'ts' || 'tsx' => Icons.javascript_rounded,
      'py' => Icons.code_rounded,
      'cs' => Icons.tag_rounded,
      'swift' => Icons.bolt_rounded,
      'json' || 'jsonc' => Icons.data_object_rounded,
      'yaml' || 'yml' => Icons.settings_suggest_outlined,
      'xml' => Icons.code_rounded,
      'sql' => Icons.storage_rounded,
      'sh' || 'bash' || 'zsh' => Icons.terminal_rounded,
      'md' => Icons.article_outlined,
      'txt' => Icons.description_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
  }

  void _toggleFolder(_TreeNode node) {
    final expanded = _expandedFolders.contains(node.path);

    setState(() {
      if (expanded) {
        _expandedFolders.remove(node.path);
      } else {
        _expandedFolders.add(node.path);
      }
    });
    widget.onExpandedFoldersChanged?.call(
      Set<String>.unmodifiable(_expandedFolders),
    );

    if (!expanded &&
        _usesLazyLoading &&
        (!node.loaded || node.error != null)) {
      unawaited(_loadDirectory(node, force: node.error != null));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    if (_usesLazyLoading) {
      if (_root.loading && !_root.loaded) {
        return const Center(
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      }

      if (_root.error != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _root.error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFFF5370),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _reloadRoot,
                child: Text(l10n?.fileActionRefresh ?? 'Retry'),
              ),
            ],
          ),
        );
      }

      if (_root.children.isEmpty &&
          !widget.destinationSelection &&
          widget.rootName.trim().isEmpty) {
        return Center(
          child: Text(
            l10n?.explorerEmptyState ?? 'No files in this project',
            style: const TextStyle(
              color: Color(0xFF9BA9B9),
              fontSize: 12,
            ),
          ),
        );
      }
    } else if (widget.files.isEmpty && !widget.destinationSelection) {
      return Center(
        child: Text(
          l10n?.explorerEmptyState ?? 'No files in this project',
          style: const TextStyle(
            color: Color(0xFF9BA9B9),
            fontSize: 12,
          ),
        ),
      );
    }

    final root = _usesLazyLoading ? _root : _buildLegacyTree();
    final showNamedRoot =
        widget.rootName.trim().isNotEmpty && !widget.destinationSelection;
    final allEntries = _visibleEntries(root);
    final entries = showNamedRoot && !_rootExpanded
        ? <_ExplorerEntry>[]
        : allEntries;

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: entries.length +
          (widget.destinationSelection ? 1 : 0) +
          (showNamedRoot ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 1),
      itemBuilder: (context, index) {
        if (widget.destinationSelection && index == 0) {
          final selectedRoot = widget.destinationPath == '';
          return Material(
            color: selectedRoot
                ? const Color(0xFF29384B)
                : Colors.transparent,
            child: ListTile(
              dense: true,
              visualDensity: const VisualDensity(vertical: -2),
              contentPadding: const EdgeInsetsDirectional.only(
                start: 12,
                end: 12,
              ),
              leading: const Icon(
                Icons.folder_open_rounded,
                size: 18,
                color: Color(0xFFFFB36B),
              ),
              title: Text(
                l10n?.explorerWorkspaceRoot ?? 'Workspace root',
                textDirection: _fileNameTextDirection(context),
                textAlign: TextAlign.start,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selectedRoot
                      ? Colors.white
                      : const Color(0xFFD4DCE7),
                  fontSize: 12,
                  fontWeight:
                      selectedRoot ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
              onTap: () => widget.onDestinationSelected?.call(''),
            ),
          );
        }

        if (showNamedRoot &&
            index == (widget.destinationSelection ? 1 : 0)) {
          return Material(
            color: Colors.transparent,
            child: ListTile(
              dense: true,
              visualDensity: const VisualDensity(vertical: -2),
              contentPadding: const EdgeInsetsDirectional.only(
                start: 12,
                end: 12,
              ),
              leading: Icon(
                _rootExpanded
                    ? Icons.folder_open_rounded
                    : Icons.folder_rounded,
                size: 18,
                color: const Color(0xFFFFB36B),
              ),
              title: Text(
                widget.rootName,
                textDirection: _fileNameTextDirection(context),
                textAlign: TextAlign.start,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFD4DCE7),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              trailing: Icon(
                _rootExpanded
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.keyboard_arrow_right_rounded,
                size: 18,
                color: const Color(0xFF9BA9B9),
              ),
              onTap: () {
                final nextValue = !_rootExpanded;
                setState(() => _rootExpanded = nextValue);
                widget.onRootExpandedChanged?.call(nextValue);
              },
            ),
          );
        }

        final entry = entries[
            index -
            (widget.destinationSelection ? 1 : 0) -
            (showNamedRoot ? 1 : 0)];
        final node = entry.node;
        final isFolder = node.isDirectory;
        final path = node.path;
        final editable =
            !isFolder && ProjectFileSupport.isEditable(path);
        final active = editable && path == widget.activePath;
        final multiSelected = widget.multiSelectedPaths.contains(path);
        final selected = widget.destinationSelection
            ? isFolder && path == widget.destinationPath
            : widget.multiSelectionMode
                ? multiSelected
                : path == widget.selectedPath || active;
        final dirty = widget.dirtyPaths.contains(path);
        final expanded = _expandedFolders.contains(path);

        return Material(
          color: selected
              ? const Color(0xFF29384B)
              : Colors.transparent,
          child: ListTile(
            dense: true,
            visualDensity: const VisualDensity(vertical: -2),
            contentPadding: EdgeInsetsDirectional.only(
              start: 12.0 +
                  (entry.depth + (showNamedRoot ? 1 : 0)) * 12.0,
              end: 12,
            ),
            leading: Icon(
              isFolder
                  ? (expanded
                      ? Icons.folder_open_rounded
                      : Icons.folder_rounded)
                  : _iconFor(path),
              size: 18,
              color: isFolder
                  ? const Color(0xFFFFB36B)
                  : active
                      ? const Color(0xFFFF7547)
                      : editable
                          ? const Color(0xFF9BA9B9)
                          : const Color(0xFF596579),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    node.name,
                    textDirection: _fileNameTextDirection(context),
                    textAlign: TextAlign.start,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected
                          ? Colors.white
                          : isFolder || editable
                              ? const Color(0xFFD4DCE7)
                              : const Color(0xFF718096),
                      fontSize: 12,
                      fontWeight: isFolder || selected
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                ),
                if (widget.multiSelectionMode) ...[
                  const SizedBox(width: 8),
                  Icon(
                    multiSelected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 17,
                    color: multiSelected
                        ? const Color(0xFFFF7547)
                        : const Color(0xFF718096),
                  ),
                ],
              ],
            ),
            subtitle: node.error == null
                ? null
                : Row(
                    children: [
                      Expanded(
                        child: Text(
                          node.error!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFFF5370),
                            fontSize: 10,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: node.loading
                            ? null
                            : () => _loadDirectory(node, force: true),
                        style: TextButton.styleFrom(
                          minimumSize: Size.zero,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          l10n?.fileActionRefresh ?? 'Retry',
                          style: const TextStyle(fontSize: 10),
                        ),
                      ),
                    ],
                  ),
            trailing: isFolder
                ? node.loading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                        ),
                      )
                    : IconButton(
                  onPressed: () {
                    if (!widget.destinationSelection &&
                        !widget.multiSelectionMode) {
                      widget.onNodeSelected?.call(node.path, true);
                    }
                    _toggleFolder(node);
                  },
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    expanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_right_rounded,
                    size: 18,
                    color: const Color(0xFF9BA9B9),
                  ),
                )
                : !editable
                    ? Tooltip(
                        message: l10n?.explorerUnsupportedFileType ??
                            'Unsupported file type',
                        child: const Icon(
                          Icons.lock_outline_rounded,
                          size: 16,
                          color: Color(0xFF718096),
                        ),
                      )
                    : dirty
                        ? Tooltip(
                            message: l10n?.unsavedChangesTitle ??
                                'Unsaved changes',
                            child: const Icon(
                              Icons.circle,
                              size: 8,
                              color: Color(0xFFFF7547),
                            ),
                          )
                        : null,
            onTap: () {
              if (widget.multiSelectionMode) {
                widget.onMultiSelectionToggle?.call(path);
                return;
              }
              if (widget.destinationSelection) {
                if (isFolder) {
                  widget.onDestinationSelected?.call(path);
                }
                return;
              }
              widget.onNodeSelected?.call(path, isFolder);
              if (isFolder) {
                _toggleFolder(node);
              } else if (editable) {
                widget.onFileSelected(path);
              }
            },
            onLongPress:
                widget.destinationSelection || widget.multiSelectionMode
                    ? null
                : () {
                    widget.onNodeSelected?.call(path, isFolder);
                    widget.onNodeLongPress?.call(path, isFolder);
                  },
          ),
        );
      },
    );
  }
}

class _TreeNode {
  _TreeNode({
    required this.name,
    required this.path,
    required this.isDirectory,
  });

  final String name;
  final String path;
  bool isDirectory;
  final Map<String, _TreeNode> children = {};
  WorkspaceFile? file;
  bool loaded = false;
  bool loading = false;
  String? error;
}

class _ExplorerEntry {
  const _ExplorerEntry({
    required this.node,
    required this.depth,
  });

  final _TreeNode node;
  final int depth;
}
