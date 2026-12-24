import 'package:material_ui/material_ui.dart';

import 'editor_panel_dock.dart';

enum ProblemsPanelPosition { top, bottom, left, right }

class ProblemsPanelDock extends StatelessWidget {
  const ProblemsPanelDock({
    super.key,
    required this.editor,
    required this.panel,
    required this.position,
    required this.height,
    required this.width,
    required this.onPositionChanged,
    required this.onHeightChanged,
    required this.onWidthChanged,
    required this.panelLabel,
    this.moveLabel,
    this.moveTooltip,
  });

  final Widget editor;
  final Widget panel;
  final ProblemsPanelPosition position;
  final double height;
  final double width;
  final ValueChanged<ProblemsPanelPosition> onPositionChanged;
  final ValueChanged<double> onHeightChanged;
  final ValueChanged<double> onWidthChanged;
  final String panelLabel;
  final String? moveLabel;
  final String? moveTooltip;

  EditorPanelPosition get _editorPosition =>
      EditorPanelPosition.values[position.index];

  @override
  Widget build(BuildContext context) {
    return EditorPanelDock(
      key: key,
      editor: editor,
      panel: panel,
      position: _editorPosition,
      height: height,
      width: width,
      keyPrefix: 'problems-panel',
      panelLabel: panelLabel,
      moveLabel: moveLabel,
      moveTooltip: moveTooltip,
      onPositionChanged: (value) {
        onPositionChanged(ProblemsPanelPosition.values[value.index]);
      },
      onHeightChanged: onHeightChanged,
      onWidthChanged: onWidthChanged,
    );
  }
}
