import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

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
  });

  final Widget editor;
  final Widget panel;
  final ProblemsPanelPosition position;
  final double height;
  final double width;
  final ValueChanged<ProblemsPanelPosition> onPositionChanged;
  final ValueChanged<double> onHeightChanged;
  final ValueChanged<double> onWidthChanged;

  bool get _vertical =>
      position == ProblemsPanelPosition.top ||
      position == ProblemsPanelPosition.bottom;

  double _boundedExtent(
    double requested,
    double available, {
    required bool vertical,
  }) {
    if (!available.isFinite || available <= 0) return 0;

    final minimumEditor = math.min(
      available,
      math.max(vertical ? 120.0 : 180.0, available * 0.35),
    );
    final maximumPanel = math.max(0.0, available - minimumEditor);
    final minimumPanel = math.min(150.0, maximumPanel);

    return requested.clamp(minimumPanel, maximumPanel).toDouble();
  }

  ProblemsPanelPosition _nearestPosition(Offset point, Size size) {
    final distances = <ProblemsPanelPosition, double>{
      ProblemsPanelPosition.top: point.dy,
      ProblemsPanelPosition.bottom: size.height - point.dy,
      ProblemsPanelPosition.left: point.dx,
      ProblemsPanelPosition.right: size.width - point.dx,
    };

    return distances.entries.reduce((a, b) {
      return a.value <= b.value ? a : b;
    }).key;
  }

  Widget _moveHandle() {
    return SizedBox(
      height: 27,
      child: Row(
        children: [
          const SizedBox(width: 10),
          const Icon(
            Icons.drag_indicator_rounded,
            size: 19,
            color: Color(0xFF9BA9B9),
          ),
          const SizedBox(width: 6),
          const Text(
            'MOVE PANEL',
            style: TextStyle(
              color: Color(0xFF9BA9B9),
              fontSize: 9,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          Tooltip(
            message: 'Drag to move Problems panel',
            child: LongPressDraggable<ProblemsPanelPosition>(
              key: const ValueKey('problems-panel-move-handle'),
              data: position,
              feedback: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF34465A),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'PROBLEMS',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
              childWhenDragging: const SizedBox(
                width: 35,
                height: 27,
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Icon(
                  Icons.open_with_rounded,
                  size: 17,
                  color: Color(0xFFFF7547),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resizeHandle({
    required bool vertical,
    required double available,
  }) {
    return GestureDetector(
      key: ValueKey(
        vertical
            ? 'problems-panel-resize-vertical'
            : 'problems-panel-resize-horizontal',
      ),
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: vertical
          ? (details) {
              final delta = position == ProblemsPanelPosition.bottom
                  ? -details.delta.dy
                  : details.delta.dy;
              onHeightChanged(
_boundedExtent(height + delta, available, vertical: true),
              );
            }
          : null,
      onHorizontalDragUpdate: vertical
          ? null
          : (details) {
              final delta = position == ProblemsPanelPosition.left
                  ? details.delta.dx
                  : -details.delta.dx;
              onWidthChanged(
_boundedExtent(width + delta, available, vertical: false),
              );
            },
      child: SizedBox(
        height: vertical ? 36 : double.infinity,
        width: vertical ? double.infinity : 36,
        child: Center(
          child: Container(
            width: vertical ? 38 : 4,
            height: vertical ? 4 : 38,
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
    return SizedBox(
      key: const ValueKey('problems-panel-area'),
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
        final size = Size(
          constraints.maxWidth,
          constraints.maxHeight,
        );

        final extent = _boundedExtent(
          _vertical ? height : width,
          _vertical ? size.height : size.width,
          vertical: _vertical,
        );

        final panelArea = _panelArea(
          extent: extent,
        );

        Widget content;

        if (_vertical) {
          final resize = _resizeHandle(
            vertical: true,
            available: size.height,
          );

          content = Column(
            children: position == ProblemsPanelPosition.top
                ? [panelArea, resize, Expanded(child: editor)]
                : [Expanded(child: editor), resize, panelArea],
          );
        } else {
          final resize = _resizeHandle(
            vertical: false,
            available: size.width,
          );

          content = Row(
            children: position == ProblemsPanelPosition.left
                ? [panelArea, resize, Expanded(child: editor)]
                : [Expanded(child: editor), resize, panelArea],
          );
        }

        return DragTarget<ProblemsPanelPosition>(
          key: const ValueKey('problems-panel-dock-area'),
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
