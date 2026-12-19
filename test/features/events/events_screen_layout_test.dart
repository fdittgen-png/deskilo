// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 -- the alerts on the page standard: at the desk the decisions waiting for me and the filters stand beside the
// feed, on a phone they head its one column; a decision taken there is written, and a failed read says so and
// recovers on Retry.
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/events.dart';

void main() {
  const beside = ValueKey('events-beside');
  const waiting = 'Waiting for your confirmation';
  final seed = [
    event(id: 'evt-pending', actor: 'member-2', status: EventStatus.pending),
    event(id: 'evt-2'),
  ];

  void size(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('at the desk the decisions stand beside the feed, and Accept decides', (tester) async {
    size(tester, const Size(1440, 1000));
    final repo = await pumpEvents(tester, seed: seed);
    expect(find.byKey(beside), findsOneWidget);
    final decisions = tester.getRect(find.text(waiting));
    final row = tester.getRect(find.text('Flo booked A1'));
    expect(row.left, greaterThan(decisions.right));

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(repo.events.firstWhere((e) => e.id == 'evt-pending').status, EventStatus.confirmed);
    expect(find.text(waiting), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a phone the decisions head the feed', (tester) async {
    size(tester, const Size(400, 1000));
    await pumpEvents(tester, seed: seed);
    expect(find.byKey(beside), findsNothing);
    final decisions = tester.getRect(find.text(waiting));
    final row = tester.getRect(find.text('Flo booked A1'));
    expect(row.top, greaterThan(decisions.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed read says so; Retry brings the feed', (tester) async {
    size(tester, const Size(1440, 1000));
    final repo = await pumpEvents(tester, seed: [event()]);
    repo.failReads = true;
    // A pull asks the feed again: the read fails and says so.
    await tester.fling(find.text('Flo booked A1'), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    final retry = find.byKey(const ValueKey('inline-banner-action'));
    expect(retry, findsOneWidget);
    expect(find.text('Flo booked A1'), findsNothing);

    repo.failReads = false;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.byKey(beside), findsOneWidget);
    expect(find.text('Flo booked A1'), findsOneWidget);
  });
}
