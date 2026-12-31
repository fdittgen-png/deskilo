// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How tall a bar of a board is: two lines for a mouse, a finger's target for a finger, one line on a compact calendar. The
// last pointer decides, and nothing moves away from under a finger.
import 'package:deskilo/core/ui/board/app_board_scope.dart';
import 'package:deskilo/core/ui/kit/kit_metrics.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../../helpers/mock_providers.dart';
import '../../../helpers/pump_app.dart';

const _desk = Size(1440, 900), _phone = Size(390, 844), _somewhere = Offset(200, 300);

/// Shows a scope around nothing and answers how tall a bar in it is now.
Future<double Function()> _pump(WidgetTester tester, Size size, {bool compact = false}) async {
  late BuildContext inside;
  await pumpApp(
    tester,
    AppBoardScope(
      zone: const UtcZone(),
      compact: compact,
      child: Builder(
        builder: (context) {
          inside = context;
          // read here, so that a new height builds this again
          return SizedBox.expand(
            child: ColoredBox(color: Colors.white, child: Text('${BoardLook.of(context).barExtent}')),
          );
        },
      ),
    ),
    size: size,
    overrides: standardTestOverrides(),
  );
  return () => BoardLook.of(inside).barExtent;
}

void main() {
  testWidgets('at a desk a bar has two lines, and is a target once a finger was used', (tester) async {
    final height = await _pump(tester, _desk), mouse = height();
    expect(mouse, lessThan(KitMetrics.minTarget));

    final finger = await tester.startGesture(_somewhere);
    await tester.pump();
    expect(height(), mouse, reason: 'nothing moves under a finger');
    await finger.up();
    await tester.pump();
    expect(height(), greaterThanOrEqualTo(KitMetrics.minTarget));

    await tester.tapAt(_somewhere, kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(height(), mouse);
  });

  testWidgets('a compact calendar has one line for a mouse, never for a finger', (tester) async {
    final height = await _pump(tester, _desk, compact: true);
    expect(height(), const BoardLook().barExtent);
    await tester.tapAt(_somewhere);
    await tester.pump();
    expect(height(), greaterThanOrEqualTo(KitMetrics.minTarget));
  });

  // #5858 -- the board opened Flutter's picker itself: twice for a double click, and with the week of the language.
  testWidgets('a double click on the days of a board opens one date picker', (tester) async {
    final controller = BoardController(anchor: Day.of(2026, 2, 3));
    await pumpApp(
      tester,
      AppBoardScope(
        zone: const UtcZone(),
        child: Align(alignment: Alignment.topCenter, child: BoardToolbar<String>(controller: controller)),
      ),
      size: _desk,
      overrides: standardTestOverrides(),
    );
    final days = tester.widget<TextButton>(
      find.ancestor(of: find.textContaining('2026'), matching: find.byType(TextButton)).first,
    );
    days.onPressed!();
    days.onPressed!();
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);

    await tester.tap(find.text('20'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsNothing);
    expect(controller.anchor, Day.of(2026, 2, 20));
  });

  testWidgets('a phone is touched before anything touched it', (tester) async {
    final height = await _pump(tester, _phone, compact: true);
    expect(height(), greaterThanOrEqualTo(KitMetrics.minTarget));
  });
}
