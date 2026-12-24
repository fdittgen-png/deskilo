// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4804 -- the values of a timetable entry's sheet. Another class chosen brings its own duration and places unless the person
// typed them; only the practitioners who give the class are offered, one who does not give a class chosen afterwards is
// unchosen, and a time outside the chosen practitioner's weekly hours is said; more places than the room holds are refused
// under the places and nothing is stored.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/ui/kit/field_pair.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/board_finders.dart';
import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String field) =>
    tester.widget<EditableText>(find.descendant(of: _key('session-timetable-$field'), matching: find.byType(EditableText))).controller.text;

/// The page with Yoga (60 minutes, 12 places) and Pilates (45 minutes, 8 places); Ana gives both and works all Monday, Ben
/// gives Yoga only; Studio 1 holds 14 and the cabin 1. Answers the timetable and the two classes' ids.
Future<(InMemorySessionTimetable, String, String)> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  Future<String> offer(String name, int minutes, int places) async {
    final made = await money.commercialTerms.createService('ws-1', name: name, priceCents: 1500, details: ServiceDetails(durationMinutes: minutes));
    await money.commercialTerms.updateService(
      made.id,
      ServiceChange(session: ServiceSessionFacts(offeredAs: ServiceOffer.klass, usualCapacity: places)),
    );
    return made.id;
  }

  final yoga = await offer('Yoga', 60, 12);
  final pilates = await offer('Pilates', 45, 8);
  final resources = InMemorySessionResources(
    offered: (_, _) async => true,
    rooms: {
      'ws-1': const [SessionRoom(id: 'room-1', name: 'Studio 1', capacity: 14), SessionRoom(id: 'cabin', name: 'Cabin')],
    },
    practitioners: {
      'ws-1': [
        SessionPractitioner(id: 'ana', displayName: 'Ana', serviceIds: {yoga, pilates}, hours: const [(weekday: 1, startMinute: 0, endMinute: 24 * 60)]),
        SessionPractitioner(id: 'ben', displayName: 'Ben', serviceIds: {yoga}),
      ],
    },
  );
  final timetable = InMemorySessionTimetable(today: () => DateTime(2026, 3, 2), location: () => tz.UTC, entries: const {'ws-1': []});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, sessionResources: resources, sessionTimetable: timetable),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/sessions/timetable'));
  await tester.pumpAndSettle();
  await pressBoardTool(tester, 'new');
  return (timetable, yoga, pilates);
}

void main() {
  testWidgets('another class brings its duration and places; a duration the person typed is kept', (tester) async {
    final (_, yoga, pilates) = await _pump(tester);
    await _tap(tester, _key('session-timetable-service-$yoga'));
    expect((_text(tester, 'duration'), _text(tester, 'capacity')), ('60', '12'));
    await _tap(tester, _key('session-timetable-service-$pilates'));
    expect((_text(tester, 'duration'), _text(tester, 'capacity')), ('45', '8'), reason: 'not the 60 and 12 of Yoga');

    await tester.enterText(find.descendant(of: _key('session-timetable-duration'), matching: find.byType(EditableText)), '50');
    await _tap(tester, _key('session-timetable-service-$yoga'));
    expect((_text(tester, 'duration'), _text(tester, 'capacity')), ('50', '12'), reason: 'the 50 typed stays; the places were Pilates\'s');
    expect(tester.takeException(), isNull);
  });

  testWidgets('only who gives the class is offered, and a practitioner who does not give the next class is unchosen', (tester) async {
    final (_, yoga, pilates) = await _pump(tester);
    await _tap(tester, _key('session-timetable-service-$yoga'));
    expect(_key('session-timetable-practitioner-ana'), findsOneWidget);
    expect(_key('session-timetable-practitioner-ben'), findsOneWidget);
    await _tap(tester, _key('session-timetable-practitioner-ben'));
    await _tap(tester, _key('session-timetable-service-$pilates'));
    expect(_key('session-timetable-practitioner-ben'), findsNothing, reason: 'Ben does not give Pilates');
    expect(_key('session-timetable-practitioner-ana'), findsOneWidget);
    await _tap(tester, _key('session-timetable-save'));
    expect(find.text('Choose a practitioner.'), findsWidgets, reason: 'Ben was unchosen, so the sheet asks again');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a time outside the practitioner\'s weekly hours is said; inside it is not', (tester) async {
    final (_, yoga, _) = await _pump(tester);
    await _tap(tester, _key('session-timetable-service-$yoga'));
    await _tap(tester, _key('session-timetable-practitioner-ana'));
    await _tap(tester, _key('session-timetable-day-3'));
    expect(find.text("This time is outside Ana's weekly hours."), findsOneWidget, reason: 'Ana works Mondays only');
    await _tap(tester, _key('session-timetable-day-1'));
    expect(_key('session-timetable-outside-hours'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('twelve places in the one-person cabin are refused under the places, and nothing is stored', (tester) async {
    final (timetable, yoga, _) = await _pump(tester);
    await _tap(tester, _key('session-timetable-service-$yoga'));
    await _tap(tester, _key('session-timetable-practitioner-ana'));
    await _tap(tester, _key('session-timetable-room-cabin'));
    await _tap(tester, _key('session-timetable-save'));
    expect(find.text('The room holds 1 person: no more places than that.'), findsOneWidget);
    expect(await timetable.entries('ws-1'), isEmpty);

    await _tap(tester, _key('session-timetable-room-room-1'));
    await _tap(tester, _key('session-timetable-save'));
    expect((await timetable.entries('ws-1')).single.capacity, 12, reason: 'Studio 1 holds 14');
    expect(tester.takeException(), isNull);
  });

  testWidgets('#4794 the duration beside the places, the first day beside the last; a class not chosen is said under its chips',
      (tester) async {
    await _pump(tester);
    // the test font draws every letter a square wide, so whether the pair fits is FieldPair's own test: here, that they
    // are one pair (side by side where both labels are whole)
    FieldPair pairOf(String field) =>
        tester.widget<FieldPair>(find.ancestor(of: _key('session-timetable-$field'), matching: find.byType(FieldPair)));
    expect(identical(pairOf('duration'), pairOf('capacity')), isTrue);
    expect(identical(pairOf('from'), pairOf('until')), isTrue);
    await _tap(tester, _key('session-timetable-save'));
    final problem = find.descendant(of: _key('session-timetable-service-error'), matching: find.byType(Text));
    expect(problem, findsOneWidget, reason: 'the problem of the chips stands under them, as a field\'s does');
    expect(tester.widget<Text>(problem).style?.color, Theme.of(tester.element(problem)).colorScheme.error);
    expect(tester.takeException(), isNull);
  });

  test('weekly hours hold a class only when one span covers it whole', () {
    const hours = [(weekday: 1, startMinute: 540, endMinute: 720)];
    expect(weeklyHoursHold(hours, weekday: 1, startMinute: 540, durationMinutes: 180), isTrue);
    expect(weeklyHoursHold(hours, weekday: 1, startMinute: 660, durationMinutes: 90), isFalse, reason: 'runs past 12:00');
    expect(weeklyHoursHold(hours, weekday: 2, startMinute: 540, durationMinutes: 60), isFalse);
    expect(weeklyHoursHold(const [], weekday: 1, startMinute: 540, durationMinutes: 60), isFalse);
  });
}
