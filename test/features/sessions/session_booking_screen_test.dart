// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- Classes: the next two weeks with their places; a place is booked, a full class's waiting list is
// joined, a booking is cancelled in time, a late cancellation is asked first, a refusal is said in words, and the page
// fits a phone.
//
// #4816 -- the places stay counted once booked, and a cancellation is confirmed first. #4951 -- each act names its class
// to a screen reader, and the keyboard stays on the class once it acted.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

Future<DemoSessionBooking> _pump(WidgetTester tester, {Size size = const Size(800, 1400), _Moving? clock}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final at = clock ?? _Moving(kTestNow);
  final book = DemoSessionBooking(at.now);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionBooking: book, clock: at),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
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

void main() {
  for (final size in const [Size(800, 1400), Size(390, 844)]) {
    testWidgets('at ${size.width.toInt()}: a place is booked, and a full class takes the person on its list', (tester) async {
      final book = await _pump(tester, size: size);
      expect(find.text('Classes'), findsWidgets);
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
    expect(tester.widget<Text>(_key('session-teacher-demo-session-pilates-3')).data, '', reason: 'Tom did not agree to be shown');
    expect(find.text('Cabine 2'), findsWidgets, reason: 'the room of the Pilates class');
    final row = tester.getSize(_key('session-class-demo-session-yoga-3').hitTestable());
    expect(row.width, lessThan(400), reason: 'a column of a table, not a stretched phone column');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a booking cancelled in time is said so; one after its deadline is asked first and marked late', (tester) async {
    await _pump(tester);
    // yoga-2 is booked for every Demo person; it starts in two days, so it is cancelled in time
    await _tap(tester, _key('session-cancel-demo-session-yoga-2'));
    // #4816 -- asked first, with the class it frees
    expect(find.text('Cancel this booking?'), findsOneWidget);
    expect(find.textContaining('Yoga flow, '), findsWidgets);
    await tester.tap(_key('session-cancel-keep'));
    await tester.pumpAndSettle();
    expect(_key('session-cancel-demo-session-yoga-2'), findsOneWidget, reason: 'keeping the place cancels nothing');
    await _tap(tester, _key('session-cancel-demo-session-yoga-2'));
    await tester.tap(_key('session-cancel-confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Cancelled in time.'), findsOneWidget);
  });

  // #4816 -- the places column keeps its count once the person booked; their place is a line of its own
  testWidgets('at the desk a booked class still says how many places it has left', (tester) async {
    final book = await _pump(tester, size: const Size(1440, 900));
    await _tap(tester, _key('session-book-demo-session-yoga-3'));
    final yoga = (await book.upcoming('ws-1', from: kTestNow, to: kTestNow.add(const Duration(days: 14))))
        .firstWhere((s) => s.id == 'demo-session-yoga-3');
    expect(tester.widget<Text>(_key('session-places-demo-session-yoga-3')).data, '${yoga.placesLeft} places left');
    expect(tester.widget<Text>(_key('session-mine-demo-session-yoga-3')).data, 'You have a place');
    final act = tester.getSize(_key('session-cancel-demo-session-yoga-3'));
    expect(act.height, lessThan(56), reason: 'the act\'s word stays on one line');
    expect(tester.takeException(), isNull);
  });

  // #4951 -- every act names its own class: the same class on other days, and two classes at one time, apart
  for (final size in const [Size(1440, 900), Size(390, 844)]) {
    testWidgets('at ${size.width.toInt()}: each act names its class to a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, size: size);
      final labels = [
        for (final e in find.byWidgetPredicate((w) => w is ButtonStyleButton && '${w.key}'.contains('session-')).evaluate())
          tester.getSemantics(find.byWidget(e.widget)).label,
      ];
      expect(labels, isNotEmpty);
      expect(labels.toSet(), hasLength(labels.length), reason: 'no two acts say the same: $labels');
      expect(labels.where((l) => !RegExp(r'^[^:]+: [^,]+, .+, .+').hasMatch(l)), isEmpty,
          reason: 'each says its word, then the class, its day and its time: $labels');
      expect(labels.where((l) => l == 'Book' || l == 'Cancel booking'), isEmpty, reason: 'no act without its class');
      expect(find.text('Book'), findsWidgets, reason: 'the button keeps its short word');
      semantics.dispose();
    });
  }

  testWidgets('on a phone a class booked from the keyboard keeps the focus on its act', (tester) async {
    await _pump(tester, size: const Size(390, 844));
    final list = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).last;
    await tester.scrollUntilVisible(_key('session-book-demo-session-yoga-3'), 200, scrollable: list);
    tester.widget<ButtonStyleButton>(_key('session-book-demo-session-yoga-3')).focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Your place is booked.'), findsOneWidget, reason: 'the key booked it');
    expect(tester.widget<ButtonStyleButton>(_key('session-cancel-demo-session-yoga-3')).focusNode!.hasFocus, isTrue);
  });

  // #4951 -- at the desk a row takes no focus of its own (#3891): its act is in the row's menu, and runs on that class
  testWidgets('at the desk the row\'s menu books that class, after the classes were narrowed', (tester) async {
    final book = await _pump(tester, size: const Size(1440, 900));
    await tester.ensureVisible(_key('records-chip-service-demo-service-pilates'));
    await tester.pump();
    await tester.tap(_key('records-chip-service-demo-service-pilates'));
    await tester.pumpAndSettle();
    await tester.tap(_key('records-row-demo-session-pilates-2'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.descendant(of: _key('records-action-book'), matching: find.text('Join the waiting list')), findsOneWidget);
    await tester.tap(_key('records-action-book'));
    await tester.pumpAndSettle();
    final me = ProviderScope.containerOf(tester.element(find.byType(Scaffold).last)).read(myMemberProvider).value!.id;
    final mine = await book.bookingsOf('ws-1', me);
    expect(mine.where((b) => b.sessionId == 'demo-session-pilates-2' && b.state == SessionBookingState.waiting), hasLength(1));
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
    await tester.tap(find.text('Keep my place'));
    await tester.pumpAndSettle();
    expect(_key('session-cancel-demo-session-yoga-1'), findsOneWidget);
    await _tap(tester, _key('session-cancel-demo-session-yoga-1'));
    await tester.tap(_key('session-cancel-late'));
    await tester.pumpAndSettle();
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
          enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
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
