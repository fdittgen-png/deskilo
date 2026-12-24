// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4816 -- a booked class keeps saying how many places it has left, and its act stays on one line.
// #4951 -- each act on Classes names its class to a screen reader (the same class on other days, and two classes at one
// time, apart); on a phone the keyboard stays on the class's act once it acted; at the desk, where a row takes no focus
// of its own, the row's menu runs the act on that class after the classes were narrowed.
import 'dart:async';

import 'package:deskilo/app/app.dart';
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

import '../../helpers/class_book.dart';
import '../../helpers/mock_providers.dart';

/// The page at [size], on the Demo's book at the tests' time.
Future<DemoSessionBooking> _pump(WidgetTester tester, {required Size size}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final book = classBook(() => kTestNow);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionBooking: book, clock: const _At()),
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

/// Scrolls the list of classes to [finder], then taps it.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  final list = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).last;
  await tester.scrollUntilVisible(finder, 200, scrollable: list);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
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
}

/// The tests' time, for the page.
class _At implements Clock {
  const _At();

  @override
  DateTime now() => kTestNow;
}
