// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- Roster: the day's sessions (mine, then all), a session's people with their state, a check-in that
// changes the row, a person marked as not come and brought back, the attendance closed said and offering nothing, the
// refusal said in words, the word for the people following the business kind, and both pages fit a phone and a tablet.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/l10n/lexicon.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/my_business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

const _yoga = 'demo-roster-session-yoga';
const _phone = Size(390, 844);
const _tablet = Size(1024, 1366);

Future<InMemorySessionRoster> _pump(
  WidgetTester tester, {
  Size size = _tablet,
  String route = Routes.sessionRoster,
  bool closed = false,
  String? kind,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final seed = demoSessionRosters(kTestNow);
  final roster = InMemorySessionRoster(
    sessions: [
      for (final s in seed.sessions)
        if (closed && s.sessionId == _yoga)
          SessionRoster(
            sessionId: s.sessionId,
            startsAt: s.startsAt,
            endsAt: s.endsAt,
            state: RosterSessionState.completed,
            service: s.service,
            practitioner: s.practitioner,
            room: s.room,
            capacity: s.capacity,
            places: s.places,
          )
        else
          s,
    ],
    mine: seed.mine,
    now: () => kTestNow,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet(),
        ),
        sessionRosterPortProvider.overrideWithValue(roster),
        if (kind != null)
          myBusinessKindsProvider.overrideWith((ref) async {
            final workspace = await ref.watch(currentWorkspaceProvider.future);
            return {workspace!.id: kind};
          }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route),
  );
  await tester.pumpAndSettle();
  return roster;
}

Finder _key(String k) => find.byKey(ValueKey(k));

String? _text(WidgetTester tester, String k) => tester.widget<Text>(_key(k)).data;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => Lexicon.installKindWords(null));

  for (final size in const [_phone, _tablet]) {
    testWidgets(
      'at ${size.width.toInt()}: the day lists my sessions, All adds the others, a tap opens the roster',
      (tester) async {
        await _pump(tester, size: size);
        expect(_key('roster-session-$_yoga'), findsOneWidget);
        expect(find.textContaining('1 here · 3 of 12 booked'), findsOneWidget);
        expect(
          _key('roster-session-demo-roster-session-barre'),
          findsNothing,
          reason: 'another practitioner: only in All',
        );
        await _tap(tester, _key('roster-scope-all'));
        expect(
          _key('roster-session-demo-roster-session-barre'),
          findsOneWidget,
        );
        await _tap(tester, _key('roster-session-$_yoga'));
        expect(find.text('Yoga flow'), findsOneWidget);
        expect(_key('roster-place-demo-roster-booking-jade'), findsOneWidget);
        expect(find.text('Participants'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'at ${size.width.toInt()}: the roster shows each state and fits',
      (tester) async {
        await _pump(tester, size: size, route: Routes.sessionRosterOf(_yoga));
        expect(find.text('Camille Roux'), findsOneWidget);
        expect(find.textContaining(RegExp(r'Came at \d\d:\d\d')), findsOneWidget);
        expect(_text(tester, 'roster-state-demo-roster-booking-hugo'), 'Did not come');
        expect(_text(tester, 'roster-state-demo-roster-booking-jade'), 'Booked');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'a day without a session says so, and the days move forward and back',
    (tester) async {
      await _pump(tester);
      await _tap(tester, _key('roster-next-day'));
      expect(_key('roster-none'), findsOneWidget);
      await _tap(tester, _key('roster-previous-day'));
      expect(_key('roster-session-$_yoga'), findsOneWidget);
    },
  );

  testWidgets(
    'a check-in changes the row; not come and undo move a place and say so',
    (tester) async {
      final roster = await _pump(tester, route: Routes.sessionRosterOf(_yoga));
      await _tap(tester, _key('roster-checkin-demo-roster-booking-jade'));
      expect(find.text('Jade Perrin is checked in.'), findsOneWidget);
      expect(_text(tester, 'roster-state-demo-roster-booking-jade'), matches(RegExp(r'Came at \d\d:\d\d')));
      expect(
        _key('roster-checkin-demo-roster-booking-jade'),
        findsNothing,
        reason: 'attended: nothing to check in',
      );
      expect(
        (await roster.roster(
          'ws-1',
          _yoga,
        )).places.firstWhere((p) => p.person == 'Jade Perrin').state,
        RosterPlaceState.attended,
      );

      await _tap(tester, _key('roster-absent-demo-roster-booking-jade'));
      expect(_text(tester, 'roster-state-demo-roster-booking-jade'), 'Did not come');
      expect(_key('roster-undo-demo-roster-booking-jade'), findsOneWidget);

      await _tap(tester, _key('roster-undo-demo-roster-booking-jade'));
      expect(_text(tester, 'roster-state-demo-roster-booking-jade'), 'Booked');
    },
  );

  testWidgets(
    'a closed attendance is said, and nobody can be checked in or marked',
    (tester) async {
      await _pump(tester, route: Routes.sessionRosterOf(_yoga), closed: true);
      expect(_key('roster-closed'), findsOneWidget);
      expect(find.text('Jade Perrin'), findsOneWidget);
      expect(_key('roster-checkin-demo-roster-booking-jade'), findsNothing);
      expect(_key('roster-absent-demo-roster-booking-jade'), findsNothing);
      expect(_key('roster-undo-demo-roster-booking-hugo'), findsNothing);
    },
  );

  testWidgets(
    'a session that has not started offers check-in but not "Did not come" yet',
    (tester) async {
      await _pump(
        tester,
        route: Routes.sessionRosterOf('demo-roster-session-pilates'),
      );
      expect(_key('roster-checkin-demo-roster-booking-louis'), findsOneWidget);
      final absent = tester.widget<TextButton>(
        _key('roster-absent-demo-roster-booking-louis'),
      );
      expect(absent.onPressed, isNull);
    },
  );

  testWidgets('a refusal is said in words', (tester) async {
    final roster = await _pump(tester, route: Routes.sessionRosterOf(_yoga));
    // the session closes on the server between the read and the tap
    final closed = await roster.roster('ws-1', _yoga);
    roster.close(closed.sessionId);
    await _tap(tester, _key('roster-checkin-demo-roster-booking-jade'));
    expect(
      find.text('The attendance of this session is closed.'),
      findsOneWidget,
    );
  });

  testWidgets('a practice says Clients, a studio Participants', (tester) async {
    await _pump(tester, route: Routes.sessionRosterOf(_yoga), kind: 'practice');
    expect(find.text('Clients'), findsOneWidget);
    expect(find.text('Participants'), findsNothing);
  });
}
