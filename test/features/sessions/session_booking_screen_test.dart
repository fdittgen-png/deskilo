// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Classes: the page opens on the first class to come, books a place with one tap and takes it back from the notice; a full
// class takes the person on its waiting list; a cancellation is asked first and says when it is late; a refusal is said in
// words; the classes narrow by class and level; the address opens a day or a class; and every width shows it whole.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/seed/demo_session_facts.dart' show demoSessionCancelHours;
import 'package:deskilo/features/sessions/domain/appointment_terms.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart' show upcomingSessionsProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/board_finders.dart';
import '../../helpers/class_book.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/session_booking.dart';
import '../../ux/experience_guards.dart';

void main() {
  testWidgets('on a phone the first day with a class is open; one tap books, and Undo gives the place back', (
    tester,
  ) async {
    final book = await pumpClassesToBook(tester);
    // this person also keeps the studio: the page is named as its row in the studio's group
    expect(find.text('Book a class'), findsWidgets);
    expect(classLine('yoga-1'), findsOneWidget, reason: 'nothing today: the first class is tomorrow');
    expect(classLine('yoga-3'), findsNothing, reason: 'one day at a time');
    await tester.tap(find.text('16'));
    await tester.pumpAndSettle();
    await tapSeen(tester, classAct('book', 'yoga-3'));
    expect(find.text('Your place is booked.'), findsOneWidget);
    expect(classAct('cancel', 'yoga-3'), findsOneWidget);
    expect(boardEntryWords(tester, 'Yoga flow'), contains('You have a place'));
    await tester.tap(find.widgetWithText(SnackBarAction, 'Undo'));
    await tester.pumpAndSettle();
    expect(classAct('book', 'yoga-3'), findsOneWidget);
    expect(await placesHeld(tester, book), isNot(contains('yoga-3')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a full class takes the person on its waiting list', (tester) async {
    final book = await pumpClassesToBook(tester, query: '?day=2026-05-19');
    await tapSeen(tester, classAct('book', 'pilates-6'));
    expect(boardEntryWords(tester, 'Pilates'), contains('On the waiting list, number'));
    expect(await placesHeld(tester, book), containsPair('pilates-6', SessionBookingState.waiting));
  });

  testWidgets('at the desk the week stands line by line, with the room, the teacher who agreed and the places', (
    tester,
  ) async {
    await pumpClassesToBook(tester, size: const Size(1440, 900));
    for (final id in const ['yoga-1', 'yoga-2', 'yoga-3']) {
      expect(classLine(id), findsOneWidget, reason: 'the week, not a day');
    }
    Finder said(String id, String words) => find.descendant(of: classLine(id), matching: find.textContaining(words));
    expect(said('yoga-3', 'Inès Morel'), findsOneWidget);
    expect(said('pilates-3', 'Teacher not named, Cabine 2'), findsOneWidget, reason: 'Tom did not agree to be shown');
    expect(
      tester.getCenter(said('yoga-3', 'Inès Morel')).dy,
      closeTo(tester.getCenter(said('yoga-3', 'Yoga flow')).dy, 1),
      reason: 'side by side',
    );
    expect(
      tester.getTopLeft(said('yoga-3', 'places left')).dx,
      tester.getTopLeft(said('pilates-3', 'Full')).dx,
      reason: 'each part under that of the line above',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the classes narrow by class and by level, and a teacher is offered only with two named', (tester) async {
    await pumpClassesToBook(tester, size: const Size(1440, 900));
    await pressBoardTool(tester, 'filters');
    expect(find.byKey(const ValueKey('board-choice-service')), findsOneWidget);
    expect(find.byKey(const ValueKey('board-choice-practitioner')), findsNothing, reason: 'only one teacher is named');
    await tester.tap(find.byKey(const ValueKey('board-choice-level')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beginner').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('board-filters-close')));
    await tester.pumpAndSettle();
    expect(classLine('barre-2'), findsOneWidget, reason: 'Barre is the beginner class');
    expect(classLine('yoga-1'), findsNothing);
    await tester.tap(
      find.descendant(of: find.byKey(const ValueKey('board-filter-level')), matching: find.byIcon(Icons.clear)),
    );
    await tester.pumpAndSettle();
    expect(classLine('yoga-1'), findsOneWidget);
  });

  testWidgets('a day without a class leads to the next one that has some', (tester) async {
    await pumpClassesToBook(tester, query: '?day=2026-05-13');
    expect(find.text('Nothing on these days.'), findsOneWidget);
    await tester.tap(find.textContaining('Next: '));
    await tester.pumpAndSettle();
    expect(classLine('yoga-1'), findsOneWidget);
  });

  testWidgets('a link to a class opens that class on its day', (tester) async {
    await pumpClassesToBook(tester, query: '?session=demo-session-yoga-5');
    expect(find.byKey(const ValueKey('class-offer')), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(classLine('yoga-5'), findsOneWidget);
  });

  testWidgets('a booking is cancelled once the person confirmed it', (tester) async {
    final book = await pumpClassesToBook(tester, query: '?day=2026-05-15');
    await tapSeen(tester, classAct('cancel', 'yoga-2'));
    expect(find.text('Cancel this booking?'), findsOneWidget);
    expect(find.textContaining('Yoga flow, '), findsWidgets, reason: 'the class it frees');
    await tapSeen(tester, find.byKey(const ValueKey('session-cancel-keep')));
    expect(await placesHeld(tester, book), contains('yoga-2'), reason: 'keeping the place cancels nothing');
    await tapSeen(tester, classAct('cancel', 'yoga-2'));
    await tapSeen(tester, find.byKey(const ValueKey('session-cancel-confirm')));
    expect(find.text('Cancelled in time.'), findsOneWidget);
    expect(await placesHeld(tester, book), isNot(contains('yoga-2')));
  });

  testWidgets('an appointment says before it is cancelled what happens to the deposit, as the server decides it', (tester) async {
    final book = await pumpClassesToBook(tester, query: '?day=2026-05-15');
    final classes = await book.upcoming('ws-1', from: kTestNow, to: kTestNow.add(const Duration(days: 14)));
    final was = classes.firstWhere((s) => s.id == 'demo-session-yoga-2');
    book
      ..put(
        BookableSession(
          id: was.id,
          serviceId: was.serviceId,
          serviceName: was.serviceName,
          practitionerId: was.practitionerId,
          startsAt: was.startsAt,
          endsAt: was.endsAt,
          capacity: was.capacity,
          taken: was.taken,
          appointment: true,
        ),
      )
      ..cancelTermsNow = (_, _, {required late, required price}) async =>
          const CancelTerms(currency: 'EUR', depositMinor: 1500, arrhes: true);
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).invalidate(upcomingSessionsProvider);
    await tester.pumpAndSettle();
    await tapSeen(tester, classAct('cancel', 'yoga-2'));
    expect(find.textContaining('are given back: the free cancellation is not over yet'), findsOneWidget);
    await tapSeen(tester, find.byKey(const ValueKey('session-cancel-keep')));
    expect(await placesHeld(tester, book), contains('yoga-2'), reason: 'reading what it costs cancels nothing');
  });

  testWidgets('after the free cancellation the question says what it may cost', (tester) async {
    final clock = MovingClock(kTestNow), book = await pumpClassesToBook(tester, clock: clock);
    await tapSeen(tester, classAct('book', 'yoga-1'));
    final classes = await book.upcoming('ws-1', from: kTestNow, to: kTestNow.add(const Duration(days: 2)));
    final yoga = classes.firstWhere((s) => s.id == 'demo-session-yoga-1');
    clock.at = yoga.startsAt.subtract(const Duration(hours: demoSessionCancelHours - 1));
    await tapSeen(tester, classAct('cancel', 'yoga-1'));
    expect(find.text('Cancel this late?'), findsOneWidget);
    await tapSeen(tester, find.byKey(const ValueKey('session-cancel-late')));
    expect(classAct('book', 'yoga-1'), findsOneWidget);
    expect(
      find.widgetWithText(SnackBarAction, 'Undo'),
      findsNothing,
      reason: 'a place given up may be somebody else\'s',
    );
  });

  testWidgets('a refusal is said in words, and nothing is booked', (tester) async {
    await pumpClassesToBook(tester, book: _Closing(() => kTestNow));
    await tapSeen(tester, classAct('book', 'yoga-1'));
    expect(find.text('Booking this session is closed: it starts too soon.'), findsOneWidget);
    expect(classAct('book', 'yoga-1'), findsOneWidget);
  });

  for (final (width, locale, scale) in const [
    (320.0, Locale('de'), 1.3),
    (390.0, Locale('de'), 1.0),
    (768.0, Locale('fr'), 1.3),
    (1366.0, Locale('de'), 1.0),
  ]) {
    testWidgets('at ${width.toInt()} in $locale with text at $scale nothing is cut and every button is a finger wide', (
      tester,
    ) async {
      await pumpClassesToBook(tester, size: Size(width, 900), locale: locale, textScale: scale);
      expect(classLine('yoga-1'), findsOneWidget);
      expect(guardProblems(tester, width: width), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}

/// The classes of these tests, where every booking is closed: the server's refusal as it raises it.
class _Closing extends ClassBook {
  _Closing(super.now);

  @override
  Future<SessionBookingAnswer> book(
    String w, {
    required String requestId,
    required String sessionId,
    required String memberId,
  }) => Future.error(const PostgrestException(message: 'refused', code: DkCode.dko08, details: '{"reason": "closed"}'));
}
