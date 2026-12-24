import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobide_editor_flutter/mobide_editor_flutter.dart';

void main() {
  const areaKey = ValueKey('explorer-panel-area');
  const verticalResizeKey = ValueKey('explorer-panel-resize-vertical');
  const horizontalResizeKey = ValueKey('explorer-panel-resize-horizontal');
  const moveHandleKey = ValueKey('explorer-panel-move-handle');
  const dockAreaKey = ValueKey('explorer-panel-dock-area');

  Future<void> pumpDock(
    WidgetTester tester, {
    EditorPanelPosition position = EditorPanelPosition.bottom,
    double height = 230,
    double width = 160,
    Size viewportSize = const Size(400, 600),
    ValueChanged<EditorPanelPosition>? onPositionChanged,
    ValueChanged<double>? onHeightChanged,
    ValueChanged<double>? onWidthChanged,
    Widget panel = const ColoredBox(color: Color(0xFF111A27)),
  }) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    tester.view.physicalSize = viewportSize;
    tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: viewportSize.width,
            height: viewportSize.height,
            child: EditorPanelDock(
              position: position,
              height: height,
              width: width,
              keyPrefix: 'explorer-panel',
              panelLabel: 'EXPLORER',
              onPositionChanged: onPositionChanged ?? (_) {},
              onHeightChanged: onHeightChanged ?? (_) {},
              onWidthChanged: onWidthChanged ?? (_) {},
              editor: const ColoredBox(color: Color(0xFF1E2938)),
              panel: panel,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('renders the Explorer dock with stable keys', (tester) async {
    await pumpDock(tester);

    expect(find.byKey(areaKey), findsOneWidget);
    expect(find.byKey(dockAreaKey), findsOneWidget);
    expect(find.byKey(moveHandleKey), findsOneWidget);
    expect(find.byKey(verticalResizeKey), findsOneWidget);
  });

  testWidgets('preserves the expanded vertical touch target', (tester) async {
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

  testWidgets('preserves the expanded horizontal touch target', (tester) async {
    double updatedWidth = 160;

    await pumpDock(
      tester,
      position: EditorPanelPosition.right,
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

  testWidgets('dragging the Explorer handle changes its dock position', (
    tester,
  ) async {
    EditorPanelPosition? updatedPosition;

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

    expect(updatedPosition, EditorPanelPosition.top);
  });

  for (final target in [
    (EditorPanelPosition.bottom, const Offset(200, 599)),
    (EditorPanelPosition.left, const Offset(1, 300)),
    (EditorPanelPosition.right, const Offset(399, 300)),
  ]) {
    testWidgets('dragging the Explorer handle to ${target.$1.name} changes its dock position', (tester) async {
      EditorPanelPosition? updatedPosition;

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
    });
  }

  testWidgets('resizes a top Explorer panel with the expanded vertical touch target', (tester) async {
    double updatedHeight = 230;

    await pumpDock(
      tester,
      position: EditorPanelPosition.top,
      onHeightChanged: (value) => updatedHeight = value,
    );

    final handle = find.byKey(verticalResizeKey);
    final rect = tester.getRect(handle);

    expect(rect.height, 36);
    expect(rect.width, 400);

    await tester.dragFrom(
      Offset(rect.left + 2, rect.center.dy),
      const Offset(0, 20),
    );
    await tester.pump();

    expect(updatedHeight, 250);
  });

  testWidgets('resizes a left Explorer panel with the expanded horizontal touch target', (tester) async {
    double updatedWidth = 160;

    await pumpDock(
      tester,
      position: EditorPanelPosition.left,
      onWidthChanged: (value) => updatedWidth = value,
    );

    final handle = find.byKey(horizontalResizeKey);
    final rect = tester.getRect(handle);

    expect(rect.width, 36);
    expect(rect.height, 600);

    await tester.dragFrom(
      Offset(rect.center.dx, rect.top + 2),
      const Offset(20, 0),
    );
    await tester.pump();

    expect(updatedWidth, 180);
  });

  testWidgets('handles a narrow horizontal dock without overflow', (tester) async {
    await pumpDock(
      tester,
      position: EditorPanelPosition.right,
      viewportSize: const Size(250, 600),
    );

    expect(find.byKey(areaKey), findsOneWidget);
    expect(find.byKey(moveHandleKey), findsOneWidget);
    expect(tester.getSize(find.byKey(areaKey)).width, 94);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps a compact horizontal dock visible below 27 pixels', (
    tester,
  ) async {
    await pumpDock(
      tester,
      position: EditorPanelPosition.right,
      viewportSize: const Size(180, 600),
      panel: const Text('PANEL_CONTENT_MUST_STAY_HIDDEN'),
    );

    expect(find.byKey(areaKey), findsOneWidget);
    expect(find.byKey(moveHandleKey), findsOneWidget);
    expect(find.text('PANEL_CONTENT_MUST_STAY_HIDDEN'), findsNothing);
    expect(tester.getSize(find.byKey(areaKey)).width, 24);
    expect(tester.takeException(), isNull);
  });

  testWidgets('drags a narrow horizontal dock without overflow', (tester) async {
    await pumpDock(
      tester,
      position: EditorPanelPosition.right,
      viewportSize: const Size(250, 600),
    );

    final handle = find.byKey(moveHandleKey);
    final dock = find.byKey(dockAreaKey);
    final dockTopLeft = tester.getTopLeft(dock);
    final gesture = await tester.startGesture(tester.getCenter(handle));

    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(dockTopLeft + const Offset(125, 300));
    await tester.pump();

    expect(tester.takeException(), isNull);

    await gesture.up();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('handles a very small viewport without overflow', (tester) async {
    await pumpDock(
      tester,
      viewportSize: const Size(20, 80),
    );

    final handle = find.byKey(verticalResizeKey);
    expect(handle, findsOneWidget);

    final rect = tester.getRect(handle);
    expect(rect.width, 20);
    expect(rect.height, 36);
    expect(tester.takeException(), isNull);
  });


  testWidgets('keeps Explorer and Problems visible in all dock combinations', (
    tester,
  ) async {
    const viewportSize = Size(400, 600);

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = viewportSize;
    tester.view.devicePixelRatio = 1;

    for (final explorerPosition in EditorPanelPosition.values) {
      for (final problemsPosition in EditorPanelPosition.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: viewportSize.width,
                height: viewportSize.height,
                child: EditorPanelDock(
                  position: explorerPosition,
                  height: 230,
                  width: 160,
                  keyPrefix: 'explorer-panel',
                  panelLabel: 'EXPLORER',
                  onPositionChanged: (_) {},
                  onHeightChanged: (_) {},
                  onWidthChanged: (_) {},
                  panel: const ColoredBox(color: Color(0xFF111A27)),
                  editor: EditorPanelDock(
                    position: problemsPosition,
                    height: 230,
                    width: 160,
                    keyPrefix: 'problems-panel',
                    panelLabel: 'PROBLEMS',
                    onPositionChanged: (_) {},
                    onHeightChanged: (_) {},
                    onWidthChanged: (_) {},
                    panel: const ColoredBox(color: Color(0xFF111A27)),
                    editor: const ColoredBox(color: Color(0xFF1E2938)),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pump();

        final explorerSize = tester.getSize(
          find.byKey(const ValueKey('explorer-panel-area')),
        );
        final problemsSize = tester.getSize(
          find.byKey(const ValueKey('problems-panel-area')),
        );

        final explorerExtent =
            explorerPosition == EditorPanelPosition.top ||
                explorerPosition == EditorPanelPosition.bottom
            ? explorerSize.height
            : explorerSize.width;

        final problemsExtent =
            problemsPosition == EditorPanelPosition.top ||
                problemsPosition == EditorPanelPosition.bottom
            ? problemsSize.height
            : problemsSize.width;

        expect(
          explorerExtent,
          greaterThan(0),
          reason: 'Explorer disappeared at $explorerPosition '
              'with Problems at $problemsPosition',
        );
        expect(
          problemsExtent,
          greaterThan(0),
          reason: 'Problems disappeared at $problemsPosition '
              'with Explorer at $explorerPosition',
        );
        expect(
          tester.takeException(),
          isNull,
          reason: 'Layout overflow at Explorer $explorerPosition '
              'and Problems $problemsPosition',
        );
      }
    }
  });


testWidgets(
  'Explorer drag over nested Problems does not move Problems',
  (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;

    EditorPanelPosition? explorerResult;
    ProblemsPanelPosition? problemsResult;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 600,
            child: EditorPanelDock(
              position: EditorPanelPosition.bottom,
              height: 230,
              width: 160,
              keyPrefix: 'explorer-panel',
              panelLabel: 'EXPLORER',
              onPositionChanged: (value) => explorerResult = value,
              onHeightChanged: (_) {},
              onWidthChanged: (_) {},
              editor: ProblemsPanelDock(
                position: ProblemsPanelPosition.right,
                height: 180,
                width: 130,
                panelLabel: 'PROBLEMS',
                onPositionChanged: (value) => problemsResult = value,
                onHeightChanged: (_) {},
                onWidthChanged: (_) {},
                editor: const ColoredBox(
                  color: Color(0xFF1E2938),
                ),
                panel: const ColoredBox(
                  color: Color(0xFF263648),
                ),
              ),
              panel: const ColoredBox(
                color: Color(0xFF111A27),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pump();

    final explorerHandle = find.byKey(
      const ValueKey('explorer-panel-move-handle'),
    );
    final problemsArea = find.byKey(
      const ValueKey('problems-panel-dock-area'),
    );

    expect(explorerHandle, findsOneWidget);
    expect(problemsArea, findsOneWidget);

    final gesture = await tester.startGesture(
      tester.getCenter(explorerHandle),
    );
    await tester.pump(const Duration(milliseconds: 600));

    await gesture.moveTo(tester.getCenter(problemsArea));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(problemsResult, isNull);
    expect(explorerResult, isNotNull);
    expect(tester.takeException(), isNull);
  },
);

testWidgets(
  'Problems drag over Explorer does not move Explorer',
  (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;

    EditorPanelPosition? explorerResult;
    ProblemsPanelPosition? problemsResult;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 600,
            child: EditorPanelDock(
              position: EditorPanelPosition.bottom,
              height: 230,
              width: 160,
              keyPrefix: 'explorer-panel',
              panelLabel: 'EXPLORER',
              onPositionChanged: (value) => explorerResult = value,
              onHeightChanged: (_) {},
              onWidthChanged: (_) {},
              editor: ProblemsPanelDock(
                position: ProblemsPanelPosition.right,
                height: 180,
                width: 130,
                panelLabel: 'PROBLEMS',
                onPositionChanged: (value) => problemsResult = value,
                onHeightChanged: (_) {},
                onWidthChanged: (_) {},
                editor: const ColoredBox(
                  color: Color(0xFF1E2938),
                ),
                panel: const ColoredBox(
                  color: Color(0xFF263648),
                ),
              ),
              panel: const ColoredBox(
                color: Color(0xFF111A27),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pump();

    final problemsHandle = find.byKey(
      const ValueKey('problems-panel-move-handle'),
    );
    final explorerArea = find.byKey(
      const ValueKey('explorer-panel-dock-area'),
    );

    expect(problemsHandle, findsOneWidget);
    expect(explorerArea, findsOneWidget);

    final gesture = await tester.startGesture(
      tester.getCenter(problemsHandle),
    );
    await tester.pump(const Duration(milliseconds: 600));

    await gesture.moveTo(tester.getCenter(explorerArea));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(explorerResult, isNull);
    expect(problemsResult, isNotNull);
    expect(tester.takeException(), isNull);
  },
);

}
