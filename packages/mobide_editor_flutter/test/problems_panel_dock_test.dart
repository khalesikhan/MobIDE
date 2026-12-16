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
    double width = 200,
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

    expect(updatedHeight, 270);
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
    double updatedWidth = 200;

    await pumpDock(
      tester,
      position: ProblemsPanelPosition.right,
      width: 200,
      onWidthChanged: (value) => updatedWidth = value,
    );

    await tester.drag(
      find.byKey(horizontalResizeKey),
      const Offset(-10, 0),
    );
    await tester.pump();

    expect(updatedWidth, 210);
  });

  testWidgets('horizontal resize handle has an expanded touch target', (tester) async {
    double updatedWidth = 200;

    await pumpDock(
      tester,
      position: ProblemsPanelPosition.right,
      width: 200,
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

    expect(updatedWidth, 220);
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

}
