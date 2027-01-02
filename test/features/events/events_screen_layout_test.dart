// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The alerts at three widths: what I have to decide stands first over the whole width, its buttons under the text on a
// phone and at the end of the row from a tablet on; at the desk the filters stand at the right of the feed. A decision
// taken there is written, and a failed read says so and recovers on Retry.
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/events.dart';

void main() {
  const beside = ValueKey('events-beside');
  const waiting = 'To decide';
  final seed = [
    event(id: 'evt-pending', actor: 'member-2', status: EventStatus.pending),
    event(id: 'evt-2'),
  ];

  void size(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  final sentence = find.descendant(
    of: find.byKey(const ValueKey('pending-decisions')),
    matching: find.textContaining('Ana booked A1'),
  );
  final accept = find.byKey(const ValueKey('pending-decisions-section-event-accept-evt-pending'));
  final filter = find.byKey(const ValueKey('events-filter-toggle'));
  final row = find.text('Flo booked A1');

  testWidgets('1440 px: the decisions over the whole width, the filters at the right of the feed', (tester) async {
    size(tester, const Size(1440, 1000));
    final repo = await pumpEvents(tester, seed: seed);
    expect(find.byKey(beside), findsOneWidget);
    final decisions = tester.getRect(find.byKey(const ValueKey('pending-decisions')));
    final below = tester.getRect(find.byKey(beside));
    expect(decisions.width, below.width);
    expect(decisions.bottom, lessThanOrEqualTo(below.top));
    expect(tester.getRect(accept).left, greaterThan(tester.getRect(sentence).right));
    expect(tester.getRect(filter).left, greaterThan(tester.getRect(row).right));

    // both answers are as high as each other, and high enough to hit
    final refuse = find.byKey(const ValueKey('pending-decisions-section-event-reject-evt-pending'));
    Finder drawn(Finder button) => find.descendant(of: button, matching: find.byType(Material)).first;
    expect(tester.getSize(drawn(accept)).height, greaterThanOrEqualTo(40));
    expect(tester.getSize(drawn(accept)).height, tester.getSize(drawn(refuse)).height);

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(repo.events.firstWhere((e) => e.id == 'evt-pending').status, EventStatus.confirmed);
    expect(find.text(waiting), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('768 px: one column, the buttons at the end of the row', (tester) async {
    size(tester, const Size(768, 1000));
    await pumpEvents(tester, seed: seed);
    expect(find.byKey(beside), findsNothing);
    expect(tester.getRect(accept).left, greaterThan(tester.getRect(sentence).right));
    expect(tester.getRect(row).top, greaterThan(tester.getRect(accept).bottom));
    expect(tester.getRect(filter).top, greaterThan(tester.getRect(row).bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('390 px: one column, the buttons under the text', (tester) async {
    size(tester, const Size(390, 1000));
    await pumpEvents(tester, seed: seed);
    expect(find.byKey(beside), findsNothing);
    expect(tester.getRect(accept).top, greaterThanOrEqualTo(tester.getRect(sentence).bottom));
    expect(tester.getRect(row).top, greaterThan(tester.getRect(accept).bottom));
    expect(tester.getRect(filter).top, greaterThan(tester.getRect(row).bottom));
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
