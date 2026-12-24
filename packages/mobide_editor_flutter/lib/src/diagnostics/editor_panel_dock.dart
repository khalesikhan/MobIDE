import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class _EditorPanelDragData {
  const _EditorPanelDragData({required this.panelId});

  final String panelId;
}

enum EditorPanelPosition { top, bottom, left, right }

class EditorPanelDock extends StatelessWidget {
  const EditorPanelDock({
    super.key,
    required this.editor,
    required this.panel,
    required this.position,
    required this.height,
    required this.width,
    required this.onPositionChanged,
    required this.onHeightChanged,
    required this.onWidthChanged,
    required this.keyPrefix,
    required this.panelLabel,
    this.moveLabel,
    this.moveTooltip,
  });

  final Widget editor;
  final Widget panel;
  final EditorPanelPosition position;
  final double height;
  final double width;
  final ValueChanged<EditorPanelPosition> onPositionChanged;
  final ValueChanged<double> onHeightChanged;
  final ValueChanged<double> onWidthChanged;
  final String keyPrefix;
  final String panelLabel;
  final String? moveLabel;
  final String? moveTooltip;

  bool get _vertical =>
      position == EditorPanelPosition.top ||
      position == EditorPanelPosition.bottom;

  double _boundedExtent(double requested, double available) {
    if (!available.isFinite || available <= 0) return 0;

    final resizeExtent = math.min(36.0, available);
    final editorSpace = math.max(0.0, available - resizeExtent);
    final minimumEditor = math.min(
      editorSpace,
      math.max(120.0, available * 0.35),
    );
    final maximumPanel = math.max(0.0, editorSpace - minimumEditor);
    final minimumPanel = math.min(150.0, maximumPanel);

    return requested.clamp(minimumPanel, maximumPanel).toDouble();
  }

  EditorPanelPosition _nearestPosition(Offset point, Size size) {
    final distances = <EditorPanelPosition, double>{
      EditorPanelPosition.top: point.dy,
      EditorPanelPosition.bottom: size.height - point.dy,
      EditorPanelPosition.left: point.dx,
      EditorPanelPosition.right: size.width - point.dx,
    };

    return distances.entries.reduce((a, b) {
      return a.value <= b.value ? a : b;
    }).key;
  }

  Widget _moveHandle() {
    final moveControl = Tooltip(
      message: moveTooltip ?? 'Drag to move $panelLabel panel',
      child: LongPressDraggable<_EditorPanelDragData>(
        key: ValueKey('$keyPrefix-move-handle'),
        data: _EditorPanelDragData(panelId: keyPrefix),
        feedback: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF34465A),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              panelLabel,
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ),
        childWhenDragging: const SizedBox(width: 23, height: 27),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 3),
          child: Icon(
            Icons.open_with_rounded,
            size: 17,
            color: Color(0xFFFF7547),
          ),
        ),
      ),
    );

    return SizedBox(
      height: 27,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 110) {
            return Align(
              alignment: Alignment.center,
              child: SizedBox(
                width: constraints.maxWidth,
                height: 27,
                child: Center(child: moveControl),
              ),
            );
          }

          return Row(
            children: [
              const SizedBox(width: 10),
              const Icon(
                Icons.drag_indicator_rounded,
                size: 19,
                color: Color(0xFF9BA9B9),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  moveLabel ?? 'MOVE $panelLabel',
                  style: const TextStyle(
                    color: Color(0xFF9BA9B9),
                    fontSize: 9,
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Spacer(),
              moveControl,
            ],
          );
        },
      ),
    );
  }

  Widget _resizeHandle({
    required bool vertical,
    required double available,
    required double crossAvailable,
  }) {
    return GestureDetector(
      key: ValueKey(
        vertical
            ? '$keyPrefix-resize-vertical'
            : '$keyPrefix-resize-horizontal',
      ),
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: vertical
          ? (details) {
              final delta = position == EditorPanelPosition.bottom
                  ? -details.delta.dy
                  : details.delta.dy;
              onHeightChanged(
                _boundedExtent(height + delta, available),
              );
            }
          : null,
      onHorizontalDragUpdate: vertical
          ? null
          : (details) {
              final delta = position == EditorPanelPosition.left
                  ? details.delta.dx
                  : -details.delta.dx;
              onWidthChanged(
                _boundedExtent(width + delta, available),
              );
            },
      child: SizedBox(
        height: vertical ? math.min(36.0, available) : double.infinity,
        width: vertical ? double.infinity : math.min(36.0, available),
        child: Center(
          child: Container(
            width: vertical
                ? math.min(38.0, crossAvailable)
                : math.min(4.0, crossAvailable),
            height: vertical
                ? math.min(4.0, crossAvailable)
                : math.min(38.0, crossAvailable),
            decoration: BoxDecoration(
              color: const Color(0xFF526477),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
    );
  }

  Widget _panelArea({required double extent}) {
    if (extent <= 0 || (_vertical && extent < 27)) {
      return SizedBox(
        key: ValueKey('$keyPrefix-area'),
        height: _vertical ? extent : null,
        width: _vertical ? null : extent,
      );
    }

    if (!_vertical && extent < 27) {
      return SizedBox(
        key: ValueKey('$keyPrefix-area'),
        width: extent,
        child: _moveHandle(),
      );
    }
    return SizedBox(
      key: ValueKey('$keyPrefix-area'),
      height: _vertical ? extent : null,
      width: _vertical ? null : extent,
      child: Column(
        children: [
          _moveHandle(),
          Expanded(child: panel),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final extent = _boundedExtent(
          _vertical ? height : width,
          _vertical ? size.height : size.width,
        );

        final panelArea = _panelArea(extent: extent);
        final resize = _resizeHandle(
          vertical: _vertical,
          available: _vertical ? size.height : size.width,
          crossAvailable: _vertical ? size.width : size.height,
        );

        final Widget content;
        if (_vertical) {
          content = Column(
            children: position == EditorPanelPosition.top
                ? [panelArea, resize, Expanded(child: editor)]
                : [Expanded(child: editor), resize, panelArea],
          );
        } else {
          content = Row(
            children: position == EditorPanelPosition.left
                ? [panelArea, resize, Expanded(child: editor)]
                : [Expanded(child: editor), resize, panelArea],
          );
        }

        return DragTarget<_EditorPanelDragData>(
          key: ValueKey('$keyPrefix-dock-area'),
          onWillAcceptWithDetails: (details) =>
              details.data.panelId == keyPrefix,
          onAcceptWithDetails: (details) {
            final renderObject = context.findRenderObject();
            if (renderObject is! RenderBox) return;

            final local = renderObject.globalToLocal(details.offset);
            onPositionChanged(_nearestPosition(local, size));
          },
          builder: (context, candidates, rejected) {
            return Stack(
              fit: StackFit.expand,
              children: [
                content,
                if (candidates.isNotEmpty)
                  IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: const Color(0xFFFF7547),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
