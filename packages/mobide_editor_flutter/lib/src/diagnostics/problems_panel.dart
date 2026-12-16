import 'package:material_ui/material_ui.dart';
import 'package:mobide_editor_engine/mobide_editor_engine.dart';

enum _ProblemFilter { all, errors, warnings, info }

class ProblemsPanel extends StatefulWidget {
  const ProblemsPanel({
    super.key,
    required this.diagnostics,
    required this.source,
    required this.onDiagnosticSelected,
  });

  final List<EditorDiagnostic> diagnostics;
  final String source;
  final ValueChanged<EditorDiagnostic> onDiagnosticSelected;

  @override
  State<ProblemsPanel> createState() => _ProblemsPanelState();
}

class _ProblemsPanelState extends State<ProblemsPanel> {
  _ProblemFilter _filter = _ProblemFilter.all;

  static const _errorColor = Color(0xFFFF5370);
  static const _warningColor = Color(0xFFFFCB6B);
  static const _infoColor = Color(0xFF82AAFF);
  static const _mutedColor = Color(0xFF9BA9B9);
  static const _panelColor = Color(0xFF111A27);

  int _count(DiagnosticSeverity severity) {
    return widget.diagnostics.where((item) => item.severity == severity).length;
  }

  List<EditorDiagnostic> get _visibleDiagnostics {
    final items = widget.diagnostics;
    final filtered = switch (_filter) {
      _ProblemFilter.all => items,
      _ProblemFilter.errors =>
        items.where((item) => item.severity == DiagnosticSeverity.error).toList(),
      _ProblemFilter.warnings =>
        items.where((item) => item.severity == DiagnosticSeverity.warning).toList(),
      _ProblemFilter.info =>
        items.where((item) => item.severity == DiagnosticSeverity.info).toList(),
    };

    return filtered;
  }

  Color _color(DiagnosticSeverity severity) {
    return switch (severity) {
      DiagnosticSeverity.error => _errorColor,
      DiagnosticSeverity.warning => _warningColor,
      DiagnosticSeverity.info => _infoColor,
    };
  }

  IconData _icon(DiagnosticSeverity severity) {
    return switch (severity) {
      DiagnosticSeverity.error => Icons.cancel_rounded,
      DiagnosticSeverity.warning => Icons.warning_amber_rounded,
      DiagnosticSeverity.info => Icons.info_outline_rounded,
    };
  }

  String _location(EditorDiagnostic diagnostic) {
    final offset = diagnostic.startOffset
        .clamp(0, widget.source.length)
        .toInt();

    var line = 1;
    var column = 1;

    for (var index = 0; index < offset; index++) {
      final codeUnit = widget.source.codeUnitAt(index);

      if (codeUnit == 13) {
        line++;
        column = 1;

        if (index + 1 < offset &&
            widget.source.codeUnitAt(index + 1) == 10) {
          index++;
        }
      } else if (codeUnit == 10) {
        line++;
        column = 1;
      } else {
        column++;
      }
    }

    final file = diagnostic.filePath ?? 'main.dart';
    return '$file · $line:$column';
  }

  Widget _filterChip(String label, int count, _ProblemFilter filter) {
    final selected = _filter == filter;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 7),
      child: ChoiceChip(
        label: Text('$label $count'),
        selected: selected,
        onSelected: (_) => setState(() => _filter = filter),
        labelStyle: TextStyle(
          fontSize: 11,
          color: selected ? Colors.white : _mutedColor,
          fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
        ),
        backgroundColor: const Color(0xFF1E2938),
        selectedColor: const Color(0xFF34465A),
        side: BorderSide(
          color: selected ? const Color(0xFFFF7547) : Colors.transparent,
        ),
        visualDensity: VisualDensity.compact,
        showCheckmark: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleDiagnostics;

    return Material(
      color: _panelColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 9, 8, 3),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded,
                    size: 17, color: _mutedColor),
                const SizedBox(width: 8),
                const Text(
                  'PROBLEMS',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${widget.diagnostics.length}',
                  style: const TextStyle(color: _mutedColor, fontSize: 11),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Show all problems',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _filter = _ProblemFilter.all),
                  icon: const Icon(Icons.filter_list_rounded,
                      size: 19, color: _mutedColor),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 35,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsetsDirectional.only(start: 12),
              children: [
                _filterChip('All', widget.diagnostics.length, _ProblemFilter.all),
                _filterChip('Errors', _count(DiagnosticSeverity.error),
                    _ProblemFilter.errors),
                _filterChip('Warnings', _count(DiagnosticSeverity.warning),
                    _ProblemFilter.warnings),
                _filterChip('Info', _count(DiagnosticSeverity.info),
                    _ProblemFilter.info),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFF263445)),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          widget.diagnostics.isEmpty
                              ? Icons.check_circle_outline_rounded
                              : Icons.filter_alt_off_rounded,
                          size: 27,
                          color: _mutedColor,
                        ),
                        const SizedBox(height: 7),
                        Text(
                          widget.diagnostics.isEmpty
                              ? 'No problems detected'
                              : 'No problems in this filter',
                          style: const TextStyle(
                              color: _mutedColor, fontSize: 12),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: visible.length,
                    separatorBuilder: (_, __) => const Divider(
                      height: 1,
                      indent: 38,
                      color: Color(0xFF263445),
                    ),
                    itemBuilder: (context, index) {
                      final diagnostic = visible[index];
                      final color = _color(diagnostic.severity);

                      return InkWell(
                        onTap: () => widget.onDiagnosticSelected(diagnostic),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                              13, 9, 10, 9),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: Icon(_icon(diagnostic.severity),
                                    size: 17, color: color),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      diagnostic.message,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xFFD4DCE7),
                                        fontSize: 12,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${_location(diagnostic)} · ${diagnostic.code}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _mutedColor,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 5),
                              const Icon(Icons.chevron_right_rounded,
                                  size: 17, color: _mutedColor),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
