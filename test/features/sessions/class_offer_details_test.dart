// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One class of Classes: what a person reads before they book it, the other dates of the same class booked one after another,
// and a booked class moved to another of its dates, taken back from the notice, or refused in words.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/class_book.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/session_booking.dart';
import '../../ux/experience_guards.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

Finder _date(String id) => _key('class-date-demo-session-$id');

Finder _said(Finder where, String words) => find.descendant(of: where, matching: find.textContaining(words));

void main() {
  testWidgets('a class says when, who, where, for whom and how many places are left', (tester) async {
    await pumpClassesToBook(tester, query: '?session=demo-session-yoga-3');
    final details = _key('class-offer');
    for (final words in ['16', '09:00', 'Inès Morel', 'All levels', 'places left']) {
      expect(_said(details, words), findsWidgets, reason: words);
    }
    expect(find.descendant(of: details, matching: classAct('book', 'yoga-3')), findsOneWidget);
    expect(_key('class-move-start'), findsNothing, reason: 'nothing is booked that could move');
    expect(_key('class-offer-calendar'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the other dates of the class are booked from there, one tap each', (tester) async {
    final book = await pumpClassesToBook(tester, query: '?session=demo-session-yoga-3');
    for (final id in const ['yoga-3', 'yoga-4', 'yoga-5']) {
      await tapSeen(tester, find.descendant(of: _key('class-offer'), matching: classAct('book', id)));
    }
    expect(await placesHeld(tester, book), {
      for (final id in const ['yoga-2', 'yoga-3', 'yoga-4', 'yoga-5', 'pilates-5']) id: SessionBookingState.booked,
      'pilates-3': SessionBookingState.waiting,
    });
    expect(_date('pilates-1'), findsNothing, reason: 'another class');
  });

  testWidgets('a booked class goes to another of its dates, and Undo brings it back', (tester) async {
    final book = await pumpClassesToBook(tester, query: '?session=demo-session-yoga-2');
    await tapSeen(tester, classAct('book', 'yoga-3'));
    await tapSeen(tester, _key('class-move-start'));
    expect(find.text('Which date instead?'), findsOneWidget);
    expect(_date('yoga-3'), findsNothing, reason: 'that date is booked already');
    await tapSeen(tester, _key('class-move-demo-session-yoga-6'));
    expect(find.textContaining('Moved to '), findsOneWidget);
    expect(await placesHeld(tester, book), allOf(contains('yoga-6'), isNot(contains('yoga-2'))));
    expect(_said(_key('class-offer'), '19'), findsWidgets, reason: 'the panel shows the date it went to');
    expect(classAct('cancel', 'yoga-6'), findsOneWidget);
    await tester.tap(_key('session-undo'));
    await tester.pumpAndSettle();
    expect(await placesHeld(tester, book), allOf(contains('yoga-2'), isNot(contains('yoga-6'))));
  });

  testWidgets('a person who changes their mind keeps the date', (tester) async {
    final book = await pumpClassesToBook(tester, query: '?session=demo-session-yoga-2');
    await tapSeen(tester, _key('class-move-start'));
    await tapSeen(tester, _key('class-move-keep'));
    expect(find.text('Other dates'), findsOneWidget);
    expect(await placesHeld(tester, book), contains('yoga-2'));
  });

  testWidgets('a class whose other dates are all full says so, and moves nowhere', (tester) async {
    await pumpClassesToBook(tester, query: '?session=demo-session-pilates-5');
    await tapSeen(tester, _key('class-move-start'));
    expect(_key('class-move-none'), findsOneWidget);
  });

  testWidgets('a move the server refuses is said in words, and the place stays where it was', (tester) async {
    final book = await pumpClassesToBook(
      tester,
      query: '?session=demo-session-yoga-2',
      book: _Invoiced(() => kTestNow),
    );
    await tapSeen(tester, _key('class-move-start'));
    await tapSeen(tester, _key('class-move-demo-session-yoga-6'));
    expect(find.textContaining('has its own invoice'), findsOneWidget);
    expect(await placesHeld(tester, book), allOf(contains('yoga-2'), isNot(contains('yoga-6'))));
    expect(_key('class-move-demo-session-yoga-7'), findsOneWidget, reason: 'another date may still be taken');
  });

  for (final (width, height, scale) in const [(320.0, 640.0, 1.3), (390.0, 844.0, 1.0), (1366.0, 768.0, 1.0)]) {
    testWidgets('at ${width.toInt()} with text at $scale the details are whole while a date is chosen', (tester) async {
      await pumpClassesToBook(
        tester,
        size: Size(width, height),
        query: '?session=demo-session-yoga-2',
        locale: const Locale('de'),
        textScale: scale,
      );
      expect(guardProblems(tester, width: width), isEmpty);
      await tapSeen(tester, _key('class-move-start'));
      expect(guardProblems(tester, width: width), isEmpty);
    });
  }
}

/// The book of these classes, where the place moved has an invoice of its own: the server's refusal as it raises it.
class _Invoiced extends ClassBook {
  _Invoiced(super.now);

  @override
  Future<SessionBookingAnswer> move(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required String sessionId,
  }) => Future.error(
    const PostgrestException(message: 'refused', code: DkCode.dko08, details: '{"reason": "place_invoiced"}'),
  );
}
