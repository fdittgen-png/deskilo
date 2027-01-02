// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Canvas zoom controls drive one shared transform: fit on load, clamp at
// max scale, centre small content, glide when animated.
import 'package:deskilo/core/ui/canvas_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _scale(TransformationController c) => c.value.getMaxScaleOnAxis();

Future<TransformationController> _pump(
  WidgetTester tester, {
  Rect? fitBounds,
  String? fitKey,
  Size contentSize = const Size(1680, 1680),
}) async {
  final controller = TransformationController();
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 400,
          height: 400,
          child: CanvasControls(
            controller: controller,
            contentSize: contentSize,
            fitBounds: fitBounds,
            fitKey: fitKey,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  // #1135 — the scrollbar thumb has a 24px minimum, and `clamp` THROWS
  // when its lower bound exceeds its upper. A canvas narrower than that
  // minimum is exactly that case, and the field trace caught it:
  //
  //   ERROR flutter: Invalid argument(s): 24.0
  //     #0 double.clamp  #1 _CanvasControlsState._thumb
  //
  // The widget is on the plan, the editor and the report designer, so
  // this is a crash on a narrow phone, not a curiosity.
  testWidgets('a canvas narrower than the minimum thumb does not throw',
      (tester) async {
    await _pump(tester, contentSize: const Size(4000, 4000));
    // A viewport far shorter than the 24px thumb minimum.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CanvasControls(
                controller: TransformationController(),
                contentSize: const Size(4000, 4000),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('zoom in / out / reset drive the shared transform',
      (tester) async {
    final controller = await _pump(tester);
    expect(_scale(controller), 1.0);

    await tester.tap(find.byKey(const ValueKey('canvas-zoom-in')));
    await tester.pumpAndSettle();
    expect(_scale(controller), greaterThan(1.0));

    final zoomed = _scale(controller);
    await tester.tap(find.byKey(const ValueKey('canvas-zoom-out')));
    await tester.pumpAndSettle();
    expect(_scale(controller), lessThan(zoomed));

    // Zoom in twice, then reset returns to identity.
    await tester.tap(find.byKey(const ValueKey('canvas-zoom-in')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('canvas-zoom-reset')));
    await tester.pumpAndSettle();
    expect(_scale(controller), 1.0);
    expect(controller.value.getTranslation().x, 0);
    expect(controller.value.getTranslation().y, 0);
  });

  testWidgets('auto-fits the fitBounds to the viewport on load', (tester) async {
    // A 200×200 office in a 400×400 viewport should scale up to ~fill it
    // (0.92 padding) — "size the office to the screen" — in the part beside
    // the zoom buttons, which take the last 64 on the right.
    final controller = await _pump(
      tester,
      fitBounds: const Rect.fromLTWH(100, 100, 200, 200),
      fitKey: 'level-1',
    );
    final scale = _scale(controller);
    expect(scale, closeTo(336 / 200 * 0.92, 0.01)); // ~1.55
    // The office centre (200,200) maps to the centre of that part (168,200).
    final centre = controller.toScene(const Offset(168, 200));
    expect(centre.dx, closeTo(200, 1));
    expect(centre.dy, closeTo(200, 1));
  });

  testWidgets('the fit shows a wide floor whole on a phone, and is the smallest scale there', (tester) async {
    const bounds = Rect.fromLTWH(0, 0, 1600, 900);
    final controller = await _pump(tester, contentSize: const Size(4000, 4000), fitBounds: bounds, fitKey: 'phone');
    final scale = controller.value.entry(0, 0);
    expect(scale, lessThan(CanvasControls.defaultMinScale));
    final left = controller.value.getTranslation().x;
    expect(left, greaterThanOrEqualTo(0));
    expect(left + bounds.width * scale, lessThanOrEqualTo(400));
    await tester.tap(find.byIcon(Icons.remove).first, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(controller.value.entry(0, 0), moreOrLessEquals(scale));
  });

  testWidgets('no fitBounds leaves the transform at identity', (tester) async {
    final controller = await _pump(tester);
    expect(_scale(controller), 1.0);
    expect(controller.value.getTranslation().x, 0);
  });

  testWidgets('zoom-in stops at maxScale and disables the button',
      (tester) async {
    final controller = await _pump(tester); // maxScale defaults to 3
    for (var i = 0; i < 6; i++) {
      final inButton = find.byKey(const ValueKey('canvas-zoom-in'));
      if (tester.widget<InkWell>(inButton).onTap == null) break;
      await tester.tap(inButton);
      await tester.pumpAndSettle();
    }
    expect(_scale(controller), closeTo(3.0, 1e-6));
    // At the ceiling the in-button is disabled (no onTap).
    expect(
      tester
          .widget<InkWell>(find.byKey(const ValueKey('canvas-zoom-in')))
          .onTap,
      isNull,
    );
  });

  testWidgets(
      'a window LARGER than the pannable span CENTRES the content — '
      'zooming out never pins a small level to the left border '
      '(field report)', (tester) async {
    // Content 100×100 + 200 margins = a 500 span; one zoom-out from
    // identity makes the 400 viewport window 560 wide — larger.
    final controller =
        await _pump(tester, contentSize: const Size(100, 100));

    await tester.tap(find.byKey(const ValueKey('canvas-zoom-out')));
    await tester.pumpAndSettle();

    final centre = controller.toScene(const Offset(200, 200));
    expect(centre.dx, closeTo(50, 1));
    expect(centre.dy, closeTo(50, 1));
  });

  testWidgets(
      '#611 — the zoom button GLIDES to its target: mid-flight the scale '
      'sits between start and target, and settle lands it exactly',
      (tester) async {
    final controller = await _pump(tester);

    await tester.tap(find.byKey(const ValueKey('canvas-zoom-in')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final mid = _scale(controller);
    expect(mid, greaterThan(1.0));
    expect(mid, lessThan(1.4));

    await tester.pumpAndSettle();
    expect(_scale(controller), closeTo(1.4, 1e-9));
  });

  testWidgets('#611 — reduced motion zooms instantly (one frame)',
      (tester) async {
    final controller = TransformationController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: CanvasControls(
                controller: controller,
                contentSize: const Size(1680, 1680),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('canvas-zoom-in')));
    await tester.pump();
    expect(_scale(controller), closeTo(1.4, 1e-9));
  });
}
