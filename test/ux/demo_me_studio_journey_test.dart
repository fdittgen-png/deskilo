// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- the Demo studio journey from Me: the reference studio's classes as the Demo answers them (its
// timetable, Bruno's own bookings, its name and time zone), through the real Me shell, Discover and the class directory
// in Me's peek. Bruno narrows the classes to a level, books one in two taps from Discover and is told the business, the
// time in its zone and until when he cancels free; he adds it to his calendar; the booked class shows in the list with
// its calendar entry, while his place on a waiting list stays a waiting place with none; he cancels after being shown
// what he cancels, and the place is given back. A full class offers no booking.
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/screens/studio_in_me.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _show(WidgetTester tester, Finder finder, {bool up = false}) => showInClasses(tester, finder, up: up);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _show(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(320, 640), Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()}: Bruno books a class of the studio from Me, adds it to his calendar and cancels it',
        (tester) async {
      final (:fixture, :saved) = await pumpStudioInMe(tester, size: size);
      final business = fixture.workspaces.workspaces.firstWhere((w) => w.id == demoFirstSpaceId);

      await tester.tap(_key('me-discover-classes'));
      await tester.pumpAndSettle();
      await _show(tester, _key('class-book-demo-session-pilates-1'));
      expect(tester.widget<FilledButton>(_key('class-book-demo-session-pilates-1')).onPressed, isNull,
          reason: 'a full class offers no booking');
      await _show(tester, _key('class-calendar-demo-session-yoga-2'));
      await _show(tester, _key('published-class-demo-session-pilates-3'));
      expect(_key('class-calendar-demo-session-pilates-3'), findsNothing,
          reason: 'a waiting place is not a booked class: it has no calendar entry');

      // the level narrows the classes: Barre is the beginner class
      await _show(tester, _key('class-filter-level'), up: true);
      await tester.tap(_key('class-filter-level'));
      await tester.pumpAndSettle();
      await tester.tap(_key('class-filter-level-Beginner').last);
      await tester.pumpAndSettle();
      expect(_key('published-class-demo-session-yoga-2'), findsNothing);
      expect(_key('published-class-demo-session-pilates-1'), findsNothing);

      await _tap(tester, _key('class-book-demo-session-barre-2'));
      expect(_key('class-booked'), findsOneWidget);
      expect(find.descendant(of: _key('class-booked'), matching: find.text(business.name)), findsOneWidget,
          reason: 'the confirmation names the business it is booked with');
      expect(tester.widget<Text>(_key('class-booked-zone')).data, contains(business.timezone));
      expect(tester.widget<Text>(_key('class-booked-cancel-by')).data, startsWith('Free cancellation until'));

      await tester.tap(_key('class-booked-calendar'));
      await tester.pumpAndSettle();
      expect(saved.values.single, contains('LOCATION:${business.name}'));
      expect(saved.values.single, contains('SUMMARY:Barre'));
      await tester.tap(_key('class-booked-done'));
      await tester.pumpAndSettle();

      expect(_key('class-calendar-demo-session-barre-2'), findsOneWidget, reason: 'the booked class keeps its calendar entry');
      await _tap(tester, _key('class-cancel-demo-session-barre-2'));
      expect(find.descendant(of: _key('class-cancel-what'), matching: find.textContaining(business.name), matchRoot: true), findsOneWidget,
          reason: 'the cancellation names the business before anything changes');
      await tester.tap(_key('class-cancel-confirm'));
      await tester.pumpAndSettle();
      expect(_key('class-book-demo-session-barre-2'), findsOneWidget, reason: 'the place is given back');
      expect(tester.takeException(), isNull);
    });
  }
}
