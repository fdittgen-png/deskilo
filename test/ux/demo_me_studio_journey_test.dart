// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- the Demo studio journey from Me: the reference studio's classes as the Demo answers them (its
// timetable, Bruno's own bookings, its name and time zone), through the real Me shell, Discover and the class directory
// in Me's peek. Bruno narrows the classes to a level, books one in two taps from Discover and is told the business, the
// time in its zone and until when he cancels free; he adds it to his calendar; the booked class shows in the list with
// its calendar entry, while his place on a waiting list stays a waiting place with none; he cancels after being shown
// what he cancels, and the place is given back. A full class offers no booking. In Me's own list his classes stand under
// his place bookings: the booked one with its free cancellation, the waiting place with its rank; cancelling it there
// moves it to Cancelled.
import 'package:deskilo/core/data/host_read.dart' show PersonalSource;
import 'package:deskilo/core/demo/data/my_reservations_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/sessions/providers/my_sessions_providers.dart';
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
      await _show(tester, _key('class-filter-level-Beginner'), up: true);
      await tester.tap(_key('class-filter-level-Beginner'));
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

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()}: Bruno finds his classes in Me\'s own list and cancels one there', (tester) async {
      final business = DemoFixture.build().workspaces.workspaces.firstWhere((w) => w.id == demoFirstSpaceId);
      // Bruno's account names the reference studio's host: his classes are read from it, as Me wires them
      final studio = PersonalSource(installationId: 'demo', workspaceIds: [business.id], labels: [business.name]);
      await pumpStudioInMe(tester, size: size, at: '/me/data?view=reservations', more: [
        myReservationsSourcesProvider.overrideWith((ref) async => [studio]),
        // no place bookings: the Demo's own reader of them, with the personal home's limits
        myReservationsRepositoryProvider.overrideWithValue(
          DemoMyReservationsRepository(installationId: 'demo', spaces: const [], workspaceName: (_) => business.name),
        ),
        mySessionsSourcesProvider.overrideWith((ref) async => [studio]),
        mySessionsLimitsProvider.overrideWith((ref) => ref.watch(myReservationsLimitsProvider.future)),
      ]);
      final list = _key('my-sessions-list');
      expect(list, findsOneWidget);
      Finder rowOf(String prefix) => find.descendant(
        of: list,
        matching: find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix)),
      );
      expect(rowOf('my-session-cancel-by-'), findsWidgets, reason: 'a booked class says until when it is cancelled free');
      expect(rowOf('my-session-giveUp-'), findsWidgets, reason: 'a waiting place is given up from the list');
      // the act, not the line that says until when it is free
      final cancel = find.descendant(of: rowOf('my-session-cancel-'), matching: find.byType(TextButton), matchRoot: true).first;
      final row = (tester.widget(cancel).key! as ValueKey<String>).value.replaceFirst('my-session-cancel-', '');
      await _tap(tester, cancel);
      expect(tester.widget<Text>(_key('my-session-question')).data, contains(business.name));
      await _tap(tester, _key('my-session-confirm'));
      expect(_key('my-session-card-$row'), findsNothing, reason: 'a cancelled class leaves Upcoming');
      await _tap(tester, _key('my-reservations-tab-cancelled'));
      expect(_key('my-session-card-$row'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
