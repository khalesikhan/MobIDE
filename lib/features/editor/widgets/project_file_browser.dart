import 'package:material_ui/material_ui.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../utils/project_file_support.dart';

class ProjectFileBrowser extends StatefulWidget {
  const ProjectFileBrowser({
    super.key,
    required this.files,
    required this.activePath,
    required this.dirtyPaths,
    required this.onFileSelected,
  });

  final List<WorkspaceFile> files;
  final String? activePath;
  final Set<String> dirtyPaths;
  final ValueChanged<String> onFileSelected;

  @override
  State<ProjectFileBrowser> createState() => _ProjectFileBrowserState();
}

class _ProjectFileBrowserState extends State<ProjectFileBrowser> {
  final Set<String> _expandedFolders = {};
  final Set<String> _knownFolderPaths = {};

  @override
  void initState() {
    super.initState();
    _syncFolders(_buildTree());
  }

  @override
  void didUpdateWidget(covariant ProjectFileBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncFolders(_buildTree());
  }

  void _syncFolders(_TreeNode root) {
    final currentFolderPaths = <String>{};

    void visit(_TreeNode node) {
      if (node.children.isEmpty) return;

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

  _TreeNode _buildTree() {
    final root = _TreeNode(name: '', path: '');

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
          () => _TreeNode(name: segment, path: currentPath),
        );

        if (index == segments.length - 1) {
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
          final aIsFolder = a.children.isNotEmpty;
          final bIsFolder = b.children.isNotEmpty;

          if (aIsFolder != bIsFolder) {
            return aIsFolder ? -1 : 1;
          }
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });

      for (final node in children) {
        result.add(_ExplorerEntry(node: node, depth: depth));

        if (node.children.isNotEmpty &&
            _expandedFolders.contains(node.path)) {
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
    final extension =
        dotIndex >= 0 ? fileName.substring(dotIndex + 1).toLowerCase() : '';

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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (widget.files.isEmpty) {
      return Center(
        child: Text(
          (l10n?.explorerEmptyState ?? 'No files in this project'),
          style: TextStyle(color: Color(0xFF9BA9B9), fontSize: 12),
        ),
      );
    }

    final entries = _visibleEntries(_buildTree());

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 1),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final node = entry.node;
        final isFolder = node.children.isNotEmpty;
        final path = node.path;
        final editable = !isFolder && ProjectFileSupport.isEditable(path);
        final selected = editable && path == widget.activePath;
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
              start: 12.0 + entry.depth * 12.0,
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
                  : selected
                      ? const Color(0xFFFF7547)
                      : editable
                          ? const Color(0xFF9BA9B9)
                          : const Color(0xFF596579),
            ),
            title: Text(
              node.name,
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
            trailing: isFolder
                ? Icon(
                    expanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_right_rounded,
                    size: 18,
                    color: const Color(0xFF9BA9B9),
                  )
                : !editable
                    ? Tooltip(
                        message: l10n?.explorerUnsupportedFileType ?? 'Unsupported file type',
                        child: Icon(
                          Icons.lock_outline_rounded,
                          size: 16,
                          color: Color(0xFF718096),
                        ),
                      )
                    : dirty
                        ? Tooltip(
                            message: l10n?.unsavedChangesTitle ?? 'Unsaved changes',
                            child: Icon(
                              Icons.circle,
                              size: 8,
                              color: Color(0xFFFF7547),
                            ),
                          )
                        : null,
            onTap: isFolder
                ? () {
                    setState(() {
                      if (expanded) {
                        _expandedFolders.remove(path);
                      } else {
                        _expandedFolders.add(path);
                      }
                    });
                  }
                : editable
                    ? () => widget.onFileSelected(path)
                    : null,
          ),
        );
      },
    );
  }
}

class _TreeNode {
  _TreeNode({required this.name, required this.path});

  final String name;
  final String path;
  final Map<String, _TreeNode> children = {};
  WorkspaceFile? file;
}

class _ExplorerEntry {
  const _ExplorerEntry({required this.node, required this.depth});

  final _TreeNode node;
  final int depth;
}
