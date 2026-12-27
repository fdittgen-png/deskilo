// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- the Demo studio journey from Me: the reference studio's classes as the Demo answers them (its
// timetable, Bruno's own bookings, its name and time zone), through the real Me shell, Discover and the class directory
// in Me's peek. Bruno narrows the classes to a level, books one in two taps from Discover and is told the business, the
// time in its zone and until when he cancels free; he adds it to his calendar, and its details still offer that later; he
// cancels after being shown what he cancels, and the place is given back. A full class and his place on a waiting list
// have no button. In Me's own list his classes stand under
// his place bookings: the booked one with its free cancellation, the waiting place with its rank; a tap opens a class
// with what can be done about it, and cancelling it there moves it to Cancelled.
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/data/host_read.dart' show PersonalSource;
import 'package:deskilo/core/demo/data/demo_sessions.dart' show DemoSessionBooking;
import 'package:deskilo/core/demo/data/my_reservations_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_course_features.dart';
import 'package:deskilo/core/ui/app_durations.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/sessions/providers/my_sessions_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import '../helpers/board_finders.dart';
import '../helpers/demo_classes.dart';
import '../helpers/screens/demo_studio.dart';
import '../helpers/screens/studio_in_me.dart';

const _leonard = 'brighton-customer-ferris', _leonardName = 'Leonard Ferris';

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _show(WidgetTester tester, Finder finder, {bool up = false}) => showInClasses(tester, finder, up: up);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _show(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Gives a page the time its reads and its movements take, whether it comes to rest or not.
Future<void> _rest(WidgetTester tester) async {
  for (var n = 0; n < 10; n++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  for (final size in const [Size(320, 640), Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()}: Bruno books a class of the studio from Me, adds it to his calendar and cancels it',
        (tester) async {
      final (:fixture, :saved) = await pumpStudioInMe(tester, size: size);
      final business = fixture.workspaces.workspaces.firstWhere((w) => w.id == demoFirstSpaceId);

      // on the smallest phone the page's main act stands behind the dots with the others
      if (_key('me-discover-classes').evaluate().isEmpty) {
        await tester.tap(_key('directory-advanced'));
        await tester.pumpAndSettle();
      }
      await tester.tap(_key('me-discover-classes'));
      await tester.pumpAndSettle();
      for (final (id, why) in [(demoFullClass, 'it is full'), (demoWaitedClass, 'he waits for a place in it')]) {
        await _show(tester, _key(id));
        expect(
          find.descendant(of: _key(id), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)),
          findsNothing,
          reason: why,
        );
      }

      // the level narrows the classes: Barre is the beginner class
      await pressBoardTool(tester, 'filters');
      await tester.tap(_key('board-choice-level'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Beginner').last);
      await tester.pumpAndSettle();
      await tester.tap(_key('board-filters-close'));
      await tester.pumpAndSettle();
      expect(_key(demoBookedClass), findsNothing);
      expect(_key(demoFullClass), findsNothing);

      await _tap(tester, _key('session-book-$demoFreeClass'));
      expect(_key('class-booked'), findsOneWidget);
      expect(find.descendant(of: _key('class-booked'), matching: find.text(business.name)), findsOneWidget,
          reason: 'the confirmation names the business it is booked with');
      expect(tester.widget<Text>(_key('class-booked-zone')).data, contains(business.timezone));
      expect(tester.widget<Text>(_key('class-booked-cancel-by')).data, startsWith('Free cancellation until'));

      await tester.tap(_key('class-booked-calendar'));
      await tester.pumpAndSettle();
      expect(saved.values.single, contains('LOCATION:${business.name}'));
      expect(saved.values.single, contains('SUMMARY:Barre'));
      expect(_key('class-booked'), findsNothing);
      // the notice that it was saved stands over the last class of the list for a moment
      await tester.pump(AppDurations.notice);
      await tester.pumpAndSettle();

      await _tap(tester, _key(demoFreeClass));
      expect(_key('class-offer-calendar'), findsOneWidget, reason: 'a booked class can still be added to a calendar');
      await tester.tap(find.byType(CloseButton).last);
      await tester.pumpAndSettle();

      await _tap(tester, _key('session-cancel-$demoFreeClass'));
      expect(find.descendant(of: _key('class-cancel-what'), matching: find.textContaining(business.name), matchRoot: true), findsOneWidget,
          reason: 'the cancellation names the business before anything changes');
      await tester.tap(_key('class-cancel-confirm'));
      await tester.pumpAndSettle();
      expect(_key('session-book-$demoFreeClass'), findsOneWidget, reason: 'the place is given back');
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
      String rowIn(String prefix, Finder part) =>
          (tester.widget(part.first).key! as ValueKey<String>).value.replaceFirst(prefix, '');
      Future<void> press(String key) async {
        await tester.tap(_key(key));
        await tester.pumpAndSettle();
      }

      final waits = find.ancestor(of: find.textContaining('On the waiting list'), matching: rowOf('my-session-state-'));
      expect(waits, findsWidgets, reason: 'a waiting place says its rank');
      final waiting = rowIn('my-session-state-', waits);
      await _tap(tester, _key('my-session-card-$waiting'));
      expect(_key('my-session-giveUp-$waiting'), findsOneWidget, reason: 'a waiting place is given up in its details');
      await press('my-session-sheet-close');

      final free = rowOf('my-session-cancel-by-');
      expect(free, findsWidgets, reason: 'a booked class says until when it is cancelled free');
      final row = rowIn('my-session-cancel-by-', free);
      await _tap(tester, _key('my-session-card-$row'));
      await press('my-session-cancel-$row');
      expect(tester.widget<Text>(_key('my-session-question')).data, contains(business.name));
      await press('my-session-confirm');
      expect(_key('my-session-card-$row'), findsNothing, reason: 'a cancelled class leaves Upcoming');
      await _tap(tester, _key('my-reservations-tab-cancelled'));
      expect(_key('my-session-card-$row'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()}: a first class on a trial; cancelled in time the trial has it again, late it has not',
        (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final demo = await pumpDemoStudio(tester, await enterDemoStudio(tester), location: '/sessions/customers');
      Future<void> press(String key) async {
        await tester.ensureVisible(_key(key).first);
        await tester.pump();
        await tester.tap(_key(key).first);
        await _rest(tester);
      }

      // the desk sells the trial, which waits for its payment, simulated as every payment of the Demo
      await showDemoCustomer(tester, _leonardName);
      await tester.ensureVisible(find.text(_leonardName).first);
      await tester.pump();
      await tester.tap(find.text(_leonardName).first);
      await _rest(tester);
      await press('desk-customer-sell');
      await press('desk-task-sell-choice');
      await press('desk-task-choice-demo-studio-product-trial');
      await press('desk-task-sell-submit');
      final invoice = (await demo.read(invoicesProvider.future)).firstWhere((i) => i.memberId == _leonard);
      // the notice of the sale goes first
      await tester.pump(const Duration(seconds: 12));
      await _rest(tester);
      demo.read(routerProvider).go('/invoices/${invoice.id}');
      await _rest(tester);
      expect(_key('demo-bar-date'), findsOneWidget, reason: 'the payment is taken in the Demo, and the page says so');
      await press('invoice-page-receive');
      await press('invoice-payment-save');

      final book = demo.read(sessionBookingPortProvider) as DemoSessionBooking;
      Future<HeldEntitlement> trial() async => (await demo.read(sessionHoldingsPortProvider)
          .holdingsOf(demoStudioSpaceId, _leonard)).entitlements.singleWhere((e) => e.kind == SessionProductKind.trial);
      expect(((await trial()).state, (await trial()).sessionsLeft), (HeldState.active, 1));

      /// The desk opens the customer: their page lists the trial with its one class, or not.
      Future<void> showsHeld(Matcher matcher) async {
        await tester.pump(const Duration(seconds: 12));
        await _rest(tester);
        for (final page in ['/invoices', '/sessions/customers']) {
          demo.read(routerProvider).go(page);
          await _rest(tester);
        }
        await showDemoCustomer(tester, _leonardName);
        await tester.ensureVisible(find.text(_leonardName).first);
        await tester.pump();
        await tester.tap(find.text(_leonardName).first);
        await _rest(tester);
        await press('desk-customer-tab-holds');
        final held = _key('desk-customer-held-${(await trial()).id}');
        expect(find.descendant(of: held, matching: find.textContaining('1 session')), matcher);
      }

      final now = book.now();
      final mine = {for (final b in await book.bookingsOf(demoStudioSpaceId, _leonard)) b.sessionId};
      final free = [
        for (final s in await book.upcoming(demoStudioSpaceId, from: now.add(const Duration(days: 3)),
            to: now.add(const Duration(days: 14))))
          if (!s.appointment && s.courseSeriesId == null && s.join != SessionJoinMode.request &&
              s.placesLeft > 0 && !mine.contains(s.id)) s,
      ];
      final first = await book.book(demoStudioSpaceId, requestId: 'b1', sessionId: free.first.id, memberId: _leonard);
      expect((await trial()).sessionsLeft, 0, reason: 'the first class is on the trial');
      final inTime = await book.cancel(demoStudioSpaceId, requestId: 'c1', bookingId: first.bookingId);
      expect((inTime.late, (await trial()).sessionsLeft), (false, 1));
      await showsHeld(findsWidgets);

      // the next one is moved to three hours from now, so that its last hour to cancel is over
      final next = free[1];
      final second = await book.book(demoStudioSpaceId, requestId: 'b2', sessionId: next.id, memberId: _leonard);
      final week = book.week!;
      final at = next.id.lastIndexOf('@');
      final entry = (await week.timetable.entries(demoStudioSpaceId)).singleWhere((e) => e.id == next.id.substring(0, at));
      final soon = tz.TZDateTime.from(now.add(const Duration(hours: 3)), week.zone);
      await week.timetable.saveDate(demoStudioSpaceId, entry.id, expectedRevision: entry.revision,
          recurrenceDate: DateTime.parse(next.id.substring(at + 1)),
          change: DateMoved(date: DateTime(soon.year, soon.month, soon.day), startMinute: soon.hour * 60 + soon.minute));
      final late = await book.cancel(demoStudioSpaceId, requestId: 'c2', bookingId: second.bookingId);
      expect((late.late, (await trial()).sessionsLeft), (true, 0));

      // a trial used up pays for nothing more and leaves what they hold
      await showsHeld(findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
