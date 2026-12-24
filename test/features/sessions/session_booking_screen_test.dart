// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- Classes: the next two weeks with their places; a place is booked, a full class's waiting list is
// joined, a booking is cancelled in time, a late cancellation is asked first, a refusal is said in words, and the page
// fits a phone.
//
// #4816 -- a cancellation is confirmed first (the acts themselves: session_booking_acts_test.dart).
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/class_book.dart';
import '../../helpers/mock_providers.dart';

Future<DemoSessionBooking> _pump(WidgetTester tester, {Size size = const Size(800, 1400), _Moving? clock}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final at = clock ?? _Moving(kTestNow);
  final book = classBook(at.now);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionBooking: book, clock: at),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionBooking));
  await tester.pumpAndSettle();
  return book;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  // the list of classes: the page's last vertical scroll (the filter field and the desk's menu scroll too)
  final list = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).last;
  await tester.scrollUntilVisible(finder, 200, scrollable: list);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Answers a question the page asked (a dialog's button).
Future<void> _answer(WidgetTester tester, Finder button) async {
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(800, 1400), Size(390, 844)]) {
    testWidgets('at ${size.width.toInt()}: a place is booked, and a full class takes the person on its list', (tester) async {
      final book = await _pump(tester, size: size);
      // #4836 -- this person also keeps the studio: the page is named as its row in the studio's group.
      expect(find.text('Book a class'), findsWidgets);
      await _tap(tester, _key('session-book-demo-session-yoga-3'));
      expect(find.text('Your place is booked.'), findsOneWidget);
      expect(_key('session-cancel-demo-session-yoga-3'), findsOneWidget);
      await _tap(tester, _key('session-book-demo-session-pilates-6'));
      // the tile says it (the notice waits behind the booking's)
      // #4689 -- a card on a phone, the places column of the table at a wider window
      final where = size.width < 600 ? _key('session-demo-session-pilates-6') : _key('session-mine-demo-session-pilates-6');
      expect(find.descendant(of: where, matching: find.textContaining('On the waiting list, number'), matchRoot: true), findsOneWidget);
      expect(_key('session-cancel-demo-session-pilates-6'), findsOneWidget);
      final all = await book.upcoming('ws-1', from: kTestNow, to: kTestNow.add(const Duration(days: 14)));
      expect(all.firstWhere((s) => s.id == 'demo-session-pilates-6').waiting, greaterThan(0));
      expect(tester.takeException(), isNull);
    });
  }

  // #3634 -- a service or a level narrows the classes (the table's chips); a teacher is offered only with two named
  Future<void> chip(WidgetTester tester, String id) async {
    await tester.ensureVisible(_key('records-chip-$id'));
    await tester.pump();
    await tester.tap(_key('records-chip-$id'));
    await tester.pumpAndSettle();
  }

  testWidgets('at 390: the classes narrow by service and by level', (tester) async {
    await _pump(tester, size: const Size(390, 844));
    expect(_key('records-chip-practitioner-demo-practitioner-ines'), findsNothing, reason: 'only one teacher is named');
    expect(_key('session-demo-session-yoga-1'), findsOneWidget);

    await chip(tester, 'service-demo-service-pilates');
    expect(_key('session-demo-session-yoga-1'), findsNothing);
    expect(_key('session-demo-session-pilates-1'), findsOneWidget);

    await chip(tester, 'level-Beginner');
    expect(_key('session-demo-session-pilates-1'), findsNothing);
    expect(_key('session-demo-session-barre-2'), findsOneWidget, reason: 'Barre is the beginner class');
    expect(tester.takeException(), isNull);
  });

  // #4689 -- at the desk a table, not a phone column: the day, the time, the class, the room and the teacher who agreed
  // to be shown; a teacher who did not is not named
  testWidgets('at the desk the classes are a table with their room and their teacher', (tester) async {
    await _pump(tester, size: const Size(1440, 900));
    // a row now opens the class's day in the calendar (#5006): only scrolled to here
    await tester.scrollUntilVisible(_key('session-class-demo-session-yoga-3'), 200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).last);
    await tester.pump();
    expect(_key('session-class-demo-session-yoga-3'), findsOneWidget);
    expect(find.descendant(of: _key('session-teacher-demo-session-yoga-3'), matching: find.text('Inès Morel'), matchRoot: true), findsOneWidget);
    // #5233 -- Tom did not agree to be shown: said so, never a blank
    expect(tester.widget<Text>(_key('session-teacher-demo-session-pilates-3')).data, 'Teacher not named', reason: 'Tom did not agree to be shown');
    expect(find.text('Cabine 2'), findsWidgets, reason: 'the room of the Pilates class');
    final row = tester.getSize(_key('session-class-demo-session-yoga-3').hitTestable());
    expect(row.width, lessThan(400), reason: 'a column of a table, not a stretched phone column');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the weeks are the ones the classes were read for, and the days from the third week on share Later', (tester) async {
    await _pump(tester, size: const Size(1440, 900));
    expect(find.textContaining('The classes of the next 8 weeks.'), findsOneWidget);
    // the Demo's classes run to the fourteenth day from today: thirteen days of their own, then Later
    final chips = find.byWidgetPredicate((w) => w is ChoiceChip && '${w.key}'.contains('class-date-'), skipOffstage: false);
    expect(chips.evaluate(), hasLength(1 + 13 + 1));
    final later = find.byKey(const ValueKey('class-date-later'), skipOffstage: false);
    expect(find.descendant(of: later, matching: find.text('Later'), skipOffstage: false), findsOneWidget);
    await tester.ensureVisible(later);
    await tester.pump();
    await _answer(tester, later);
    expect(_key('session-class-demo-session-yoga-14'), findsOneWidget);
    expect(_key('session-class-demo-session-yoga-3'), findsNothing);
    await _answer(tester, later);
    expect(_key('session-class-demo-session-yoga-1'), findsOneWidget, reason: 'Later chosen again shows every class');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a booking cancelled in time is said so; one after its deadline is asked first and marked late', (tester) async {
    await _pump(tester);
    // yoga-2 is booked for every Demo person; it starts in two days, so it is cancelled in time
    await _tap(tester, _key('session-cancel-demo-session-yoga-2'));
    // #4816 -- asked first, with the class it frees
    expect(find.text('Cancel this booking?'), findsOneWidget);
    expect(find.textContaining('Yoga flow, '), findsWidgets);
    await _answer(tester, _key('session-cancel-keep'));
    expect(_key('session-cancel-demo-session-yoga-2'), findsOneWidget, reason: 'keeping the place cancels nothing');
    await _tap(tester, _key('session-cancel-demo-session-yoga-2'));
    await _answer(tester, _key('session-cancel-confirm'));
    expect(find.text('Cancelled in time.'), findsOneWidget);
  });

  testWidgets('a late cancellation asks first, and keeping the place cancels nothing', (tester) async {
    final clock = _Moving(kTestNow);
    final book = await _pump(tester, clock: clock);
    await _tap(tester, _key('session-book-demo-session-yoga-1'));
    // eleven hours before yoga-1 starts: past its twelve-hour deadline
    final yoga = (await book.upcoming('ws-1', from: kTestNow, to: kTestNow.add(const Duration(days: 2))))
        .firstWhere((s) => s.id == 'demo-session-yoga-1');
    clock.at = yoga.startsAt.subtract(const Duration(hours: 11));
    await _tap(tester, _key('session-cancel-demo-session-yoga-1'));
    expect(find.text('Cancel this late?'), findsOneWidget);
    await _answer(tester, find.text('Keep my place'));
    expect(_key('session-cancel-demo-session-yoga-1'), findsOneWidget);
    await _tap(tester, _key('session-cancel-demo-session-yoga-1'));
    await _answer(tester, _key('session-cancel-late'));
    // the notice waits behind the booking's: the tile and the book say it
    expect(_key('session-book-demo-session-yoga-1'), findsOneWidget);
    final me = ProviderScope.containerOf(tester.element(find.byType(Scaffold).last)).read(myMemberProvider).value!.id;
    final mine = await book.bookingsOf('ws-1', me);
    final cancelled = mine.where((b) => b.sessionId == 'demo-session-yoga-1' && b.state == SessionBookingState.cancelled);
    expect(cancelled.where((b) => b.cancelledLate), hasLength(2), reason: 'the seeded late one, and this one');
  });

  testWidgets('a refusal is said in words', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(sessionBooking: _Closing(() => kTestNow)),
          enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
        ],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionBooking));
    await tester.pumpAndSettle();
    await _tap(tester, _key('session-book-demo-session-yoga-3'));
    expect(find.text('Booking this session is closed: it starts too soon.'), findsOneWidget);
    expect(_key('session-book-demo-session-yoga-3'), findsOneWidget, reason: 'nothing was booked');
  });
}

/// The Demo's book, where every booking is closed: the server's refusal as it raises it.
class _Closing extends DemoSessionBooking {
  _Closing(super.now);

  @override
  Future<SessionBookingAnswer> book(String w, {required String requestId, required String sessionId, required String memberId}) =>
      Future.error(const PostgrestException(message: 'refused', code: DkCode.dko08, details: '{"reason": "closed"}'));
}

/// The time of the page and of the Demo's book, moved by the test.
class _Moving implements Clock {
  _Moving(this.at);

  DateTime at;

  @override
  DateTime now() => at;
}
