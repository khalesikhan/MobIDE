import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobide_editor_flutter/mobide_editor_flutter.dart';

void main() {
  const panelAreaKey = ValueKey('problems-panel-area');
  const verticalResizeKey = ValueKey('problems-panel-resize-vertical');
  const horizontalResizeKey = ValueKey('problems-panel-resize-horizontal');
  const moveHandleKey = ValueKey('problems-panel-move-handle');
  const dockAreaKey = ValueKey('problems-panel-dock-area');

  Future<void> pumpDock(
    WidgetTester tester, {
    ProblemsPanelPosition position = ProblemsPanelPosition.bottom,
    double height = 230,
    double width = 160,
    ValueChanged<ProblemsPanelPosition>? onPositionChanged,
    ValueChanged<double>? onHeightChanged,
    ValueChanged<double>? onWidthChanged,
  }) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

tester.view.physicalSize = const Size(400, 600);
tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 600,
            child: ProblemsPanelDock(
              position: position,
              height: height,
              width: width,
              onPositionChanged: onPositionChanged ?? (_) {},
              onHeightChanged: onHeightChanged ?? (_) {},
              onWidthChanged: onWidthChanged ?? (_) {},
              panelLabel: 'PROBLEMS',
              editor: const ColoredBox(color: Color(0xFF1E2938)),
              panel: const ColoredBox(color: Color(0xFF111A27)),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('supports all four panel positions', (tester) async {
    for (final position in ProblemsPanelPosition.values) {
      await pumpDock(tester, position: position);

      expect(find.byKey(panelAreaKey), findsOneWidget);
      expect(find.byKey(dockAreaKey), findsOneWidget);

      if (position == ProblemsPanelPosition.top ||
          position == ProblemsPanelPosition.bottom) {
        expect(find.byKey(verticalResizeKey), findsOneWidget);
        expect(find.byKey(horizontalResizeKey), findsNothing);
      } else {
        expect(find.byKey(horizontalResizeKey), findsOneWidget);
        expect(find.byKey(verticalResizeKey), findsNothing);
      }
    }
  });

  testWidgets('vertical resize changes panel height', (tester) async {
    double updatedHeight = 230;

    await pumpDock(
      tester,
      onHeightChanged: (value) => updatedHeight = value,
    );

    await tester.drag(
      find.byKey(verticalResizeKey),
      const Offset(0, -60),
    );
    await tester.pump();

    expect(updatedHeight, 290);
  });

  testWidgets('vertical resize handle has an expanded touch target', (tester) async {
    double updatedHeight = 230;

    await pumpDock(
      tester,
      onHeightChanged: (value) => updatedHeight = value,
    );

    final handle = find.byKey(verticalResizeKey);
    final rect = tester.getRect(handle);

    expect(rect.height, 36);
    expect(rect.width, 400);

    await tester.dragFrom(
      Offset(rect.left + 2, rect.center.dy),
      const Offset(0, -20),
    );
    await tester.pump();

    expect(updatedHeight, 250);
  });

  testWidgets('horizontal resize changes panel width', (tester) async {
    double updatedWidth = 160;

    await pumpDock(
      tester,
      position: ProblemsPanelPosition.right,
      width: 160,
      onWidthChanged: (value) => updatedWidth = value,
    );

    await tester.drag(
      find.byKey(horizontalResizeKey),
      const Offset(-10, 0),
    );
    await tester.pump();

    expect(updatedWidth, 170);
  });

  testWidgets('horizontal resize handle has an expanded touch target', (tester) async {
    double updatedWidth = 160;

    await pumpDock(
      tester,
      position: ProblemsPanelPosition.right,
      width: 160,
      onWidthChanged: (value) => updatedWidth = value,
    );

    final handle = find.byKey(horizontalResizeKey);
    final rect = tester.getRect(handle);

    expect(rect.width, 36);
    expect(rect.height, 600);

    await tester.dragFrom(
      Offset(rect.center.dx, rect.top + 2),
      const Offset(-20, 0),
    );
    await tester.pump();

    expect(updatedWidth, 180);
  });

  testWidgets('panel extent preserves editor space', (tester) async {
    await pumpDock(
      tester,
      height: 1000,
    );

    final panelSize = tester.getSize(find.byKey(panelAreaKey));

    expect(panelSize.height, lessThanOrEqualTo(390));
    expect(panelSize.height, greaterThan(0));
  });

  testWidgets('dragging the move handle changes dock position',
      (tester) async {
    ProblemsPanelPosition? updatedPosition;

    await pumpDock(
      tester,
      onPositionChanged: (value) => updatedPosition = value,
    );

    final handle = find.byKey(moveHandleKey);
    final dock = find.byKey(dockAreaKey);
    final dockTopLeft = tester.getTopLeft(dock);

    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 600));

    await gesture.moveTo(dockTopLeft + const Offset(200, 1));
    await tester.pump();

    await gesture.up();
    await tester.pump();

    expect(updatedPosition, ProblemsPanelPosition.top);
  });

  for (final target in [
    (ProblemsPanelPosition.bottom, const Offset(200, 599)),
    (ProblemsPanelPosition.left, const Offset(1, 300)),
    (ProblemsPanelPosition.right, const Offset(399, 300)),
  ]) {
    testWidgets(
      'dragging the Problems handle to ${target.$1.name} changes its dock position',
      (tester) async {
        ProblemsPanelPosition? updatedPosition;

        await pumpDock(
          tester,
          onPositionChanged: (value) => updatedPosition = value,
        );

        final handle = find.byKey(moveHandleKey);
        final dock = find.byKey(dockAreaKey);
        final dockTopLeft = tester.getTopLeft(dock);
        final gesture = await tester.startGesture(tester.getCenter(handle));
        await tester.pump(const Duration(milliseconds: 600));

        await gesture.moveTo(dockTopLeft + target.$2);
        await tester.pump();
        await gesture.up();
        await tester.pump();

        expect(updatedPosition, target.$1);
      },
    );
  }


  testWidgets('nested Explorer and Problems docks retain both dock areas',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;

    for (final explorerPosition in EditorPanelPosition.values) {
      for (final problemsPosition in ProblemsPanelPosition.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 600,
                child: EditorPanelDock(
                  position: explorerPosition,
                  height: 260,
                  width: 140,
                  keyPrefix: 'explorer-panel',
                  panelLabel: 'EXPLORER',
                  onPositionChanged: (_) {},
                  onHeightChanged: (_) {},
                  onWidthChanged: (_) {},
                  editor: ProblemsPanelDock(
                    position: problemsPosition,
                    height: 180,
                    width: 130,
                    panelLabel: 'PROBLEMS',
                    onPositionChanged: (_) {},
                    onHeightChanged: (_) {},
                    onWidthChanged: (_) {},
                    editor: const ColoredBox(color: Color(0xFF1E2938)),
                    panel: const ColoredBox(color: Color(0xFF263648)),
                  ),
                  panel: const ColoredBox(color: Color(0xFF111A27)),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const ValueKey('explorer-panel-dock-area')),
            findsOneWidget);
        expect(find.byKey(const ValueKey('problems-panel-dock-area')),
            findsOneWidget);
      }
    }
  });

}
