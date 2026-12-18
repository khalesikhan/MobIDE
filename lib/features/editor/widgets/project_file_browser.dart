import 'package:material_ui/material_ui.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';
import '../utils/project_file_support.dart';

class ProjectFileBrowser extends StatelessWidget {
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

  IconData _iconFor(String path) {
    final extension = path.split('.').last.toLowerCase();

    return switch (extension) {
      'dart' => Icons.flutter_dash_rounded,
      'html' || 'htm' => Icons.html_rounded,
      'css' => Icons.css_rounded,
      'js' => Icons.javascript_rounded,
      'py' => Icons.code_rounded,
      'cs' => Icons.tag_rounded,
      'swift' => Icons.bolt_rounded,
      'json' => Icons.data_object_rounded,
      'yaml' || 'yml' => Icons.settings_suggest_outlined,
      'xml' => Icons.code_rounded,
      'sql' => Icons.storage_rounded,
      'sh' => Icons.terminal_rounded,
      'md' => Icons.article_outlined,
      'txt' => Icons.description_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    if (files.isEmpty) {
      return const Center(
        child: Text(
          'No files in this project',
          style: TextStyle(color: Color(0xFF9BA9B9), fontSize: 12),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: files.length,
      separatorBuilder: (_, _) => const SizedBox(height: 1),
      itemBuilder: (context, index) {
        final path = files[index].path;
        final editable = ProjectFileSupport.isEditable(path);
        final selected = editable && path == activePath;
        final dirty = dirtyPaths.contains(path);
        final depth = '/'.allMatches(path).length;

        return Material(
          color: selected
              ? const Color(0xFF29384B)
              : Colors.transparent,
          child: ListTile(
            dense: true,
            visualDensity: const VisualDensity(vertical: -2),
            contentPadding: EdgeInsetsDirectional.only(
              start: 12.0 + depth * 12.0,
              end: 12,
            ),
            leading: Icon(
              _iconFor(path),
              size: 18,
              color: selected
                  ? const Color(0xFFFF7547)
                  : editable
                      ? const Color(0xFF9BA9B9)
                      : const Color(0xFF596579),
            ),
            title: Text(
              path.split('/').last,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected
                    ? Colors.white
                    : editable
                        ? const Color(0xFFD4DCE7)
                        : const Color(0xFF718096),
                fontSize: 12,
                fontWeight:
                    selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            subtitle: depth > 0
                ? Text(
                    path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF718096),
                      fontSize: 9,
                    ),
                  )
                : null,
            trailing: !editable
                ? const Tooltip(
                    message: 'Unsupported file type',
                    child: Icon(
                      Icons.lock_outline_rounded,
                      size: 16,
                      color: Color(0xFF718096),
                    ),
                  )
                : dirty
                    ? const Tooltip(
                        message: 'Unsaved changes',
                        child: Icon(
                          Icons.circle,
                          size: 8,
                          color: Color(0xFFFF7547),
                        ),
                      )
                    : null,
            onTap: editable ? () => onFileSelected(path) : null,
          ),
        );
      },
    );
  }
}
