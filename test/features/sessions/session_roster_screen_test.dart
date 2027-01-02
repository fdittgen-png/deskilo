// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- Roster: the day's sessions (mine, then all), a session's people with their state, a check-in that
// changes the row, a person marked as not come and brought back, the attendance closed said and offering nothing, the
// refusal said in words, the word for the people following the business kind, and both pages fit a phone and a tablet.
// A no-show of a closed attendance is reported as checked in late: sent for review, the row unchanged until decided.
// #4691 -- the day said without a time, someone who gives no class opened on all of them, and at the desk the day's list
// beside the chosen session's people, a check-in one click in that pane.
// A day on which the reader gives no class says that, and how many others there are with the way to them; it says that
// there is no class only where nobody gives one. Where the classes of the others could not be read, it says so and asks
// again.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/l10n/lexicon.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/presentation/roster_refusal_text.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/my_business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

const _yoga = 'demo-roster-session-yoga';
const _barre = 'demo-roster-session-barre';
const _pilates = 'demo-roster-session-pilates';
const _phone = Size(390, 844);

DateTime _yogaStart(List<SessionRoster> sessions) => sessions.firstWhere((s) => s.sessionId == _yoga).startsAt;
const _tablet = Size(1024, 1366);

/// The classes of everybody cannot be read while [down]; the reader's own can.
class _OthersUnread extends InMemorySessionRoster {
  _OthersUnread({required super.sessions, required super.mine, required super.now, required this.down});

  bool down;

  @override
  Future<List<RosterDaySession>> day(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    bool mine = true,
  }) async => !mine && down
      ? throw StateError('offline') // an Error is not tried again by itself, so the failure stands at once
      : await super.day(workspaceId, from: from, to: to, mine: mine);
}

Future<_OthersUnread> _pump(
  WidgetTester tester, {
  Size size = _tablet,
  String route = Routes.sessionRoster,
  bool closed = false,
  String? kind,
  Set<String>? mine,
  bool givesOtherDay = false,
  bool othersUnread = false,
  String language = 'en',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final seed = demoSessionRosters(kTestNow);
  final roster = _OthersUnread(
    down: othersUnread,
    sessions: [
      // [givesOtherDay]: the reader gives one class two days earlier; the classes of today are the two of others
      for (final s in seed.sessions.where((s) => !givesOtherDay || {_yoga, _barre, _pilates}.contains(s.sessionId)))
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
        else if (givesOtherDay && s.sessionId == _pilates)
          SessionRoster(
            sessionId: s.sessionId,
            startsAt: s.startsAt.subtract(const Duration(days: 2)),
            endsAt: s.endsAt.subtract(const Duration(days: 2)),
            state: s.state,
            service: s.service,
            practitioner: s.practitioner,
            room: s.room,
            capacity: s.capacity,
            places: s.places,
          )
        else if (s.sessionId == _barre)
          // #4691 -- the day is the business's (Paris): two hours after the yoga keeps the barre on the same business
          // day whatever the zone of the machine running the test.
          SessionRoster(
            sessionId: s.sessionId,
            startsAt: _yogaStart(seed.sessions).add(const Duration(hours: 2)),
            endsAt: _yogaStart(seed.sessions).add(const Duration(hours: 3)),
            state: s.state,
            service: s.service,
            practitioner: s.practitioner,
            room: s.room,
            capacity: s.capacity,
            places: s.places,
          )
        else
          s,
    ],
    mine: mine ?? (givesOtherDay ? {_pilates} : seed.mine),
    now: () => kTestNow,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionRoster: roster),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
        ),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()..languageCode = language),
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
        expect(find.textContaining('1 here · 3 booked of 12 places'), findsOneWidget);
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
        // #3635 -- how the person came in, when it was not staff from the roster
        expect(_text(tester, 'roster-state-demo-roster-booking-camille'), endsWith(' · Checked in from the app'));
        expect(_text(tester, 'roster-state-demo-roster-booking-hugo'), 'Did not come');
        expect(_text(tester, 'roster-state-demo-roster-booking-jade'), 'Booked');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('#4691: the day is said as a date, never with a midnight time', (tester) async {
    await _pump(tester);
    expect(_text(tester, 'roster-day'), isNot(matches(RegExp(r'\d:\d\d'))));
  });

  testWidgets('#4691: someone who gives no class opens on all of them, and is not offered "Mine"', (tester) async {
    await _pump(tester, mine: const {});
    expect(_key('roster-scope'), findsNothing);
    expect(_key('roster-none'), findsNothing);
    expect(_key('roster-session-$_yoga'), findsOneWidget);
    expect(_key('roster-session-demo-roster-session-barre'), findsOneWidget);
  });

  for (final width in const [1024.0, 1440.0, 1920.0]) {
    testWidgets('#4691 at ${width.toInt()}: the day\'s list beside the chosen session\'s people, a check-in one click', (
      tester,
    ) async {
      await _pump(tester, size: Size(width, 900));
      expect(_key('roster-choose-one'), findsOneWidget);
      final listRight = tester.getTopRight(_key('roster-session-$_yoga')).dx;
      await tester.tap(_key('roster-session-$_yoga'));
      await tester.pumpAndSettle();
      expect(_key('roster-beside-$_yoga'), findsOneWidget, reason: 'the people stand beside the list, no page is pushed');
      expect(_key('roster-previous-day'), findsOneWidget, reason: 'the day switcher stays above the list');
      final place = _key('roster-place-demo-roster-booking-jade');
      expect(tester.getTopLeft(place).dx, greaterThan(listRight));
      // each row also says what paid the place, so the third person may stand below the fold
      await tester.ensureVisible(_key('roster-checkin-demo-roster-booking-jade'));
      await tester.pumpAndSettle();
      await tester.tap(_key('roster-checkin-demo-roster-booking-jade'));
      await tester.pumpAndSettle();
      expect(_text(tester, 'roster-state-demo-roster-booking-jade'), matches(RegExp(r'Came at \d\d:\d\d')));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a class is one button named by its service, its time and its places, and its bar is not announced', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);
    final names = RegExp(r'^.+, \d\d:\d\d, 3 of 12 places$');
    final node = tester.getSemantics(_key('roster-session-$_yoga'));
    final data = node.getSemanticsData();
    expect(data.label, matches(names));
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    expect(node.childrenCount, 0, reason: 'neither the words nor the bar are said again inside it');
    final bar = find.descendant(of: _key('roster-session-$_yoga'), matching: find.byType(LinearProgressIndicator));
    expect(bar, findsOneWidget, reason: 'the bar is still drawn');
    semantics.dispose();
  });

  testWidgets('at the desk a class opened has its own address, and Back returns to the day', (tester) async {
    await _pump(tester, size: const Size(1440, 900), route: '${Routes.sessionRoster}?mine=false');
    final router = GoRouter.of(tester.element(_key('roster-choose-one')));
    String path() => router.state.uri.path;
    expect(path(), Routes.sessionRoster);
    await _tap(tester, _key('roster-session-$_yoga'));
    expect(path(), Routes.sessionRosterOf(_yoga));
    await _tap(tester, _key('roster-session-$_barre'));
    expect(path(), Routes.sessionRosterOf(_barre));
    expect(_key('roster-beside-$_barre'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(path(), Routes.sessionRoster, reason: 'one step back, however many classes were looked at');
    expect(_key('roster-choose-one'), findsOneWidget);
    expect(_key('roster-session-$_barre'), findsOneWidget, reason: 'the day still shows every class');
  });

  testWidgets('a check-in that comes too early says when it opens, and without a time only that it is too early', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (c) {
              context = c;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    await tester.pump(); // the words are read
    PostgrestException refused(String details) =>
        PostgrestException(message: 'refused', code: DkCode.dko14, details: details);
    final opens = kTestNow.toUtc().add(const Duration(minutes: 5)).toIso8601String();
    expect(
      rosterRefusalText(context, refused('{"reason": "too_early", "opens_at": "$opens"}')),
      matches(RegExp(r'^Check-in opens at \d\d:\d\d\.$')),
    );
    final old = rosterRefusalText(context, refused('{"reason": "too_early"}'));
    expect(old, isNotNull);
    expect(old, isNot(contains('opens at')));
  });

  testWidgets(
    'a day without a session says so, and the days move forward and back',
    (tester) async {
      await _pump(tester);
      await _tap(tester, _key('roster-next-day'));
      expect(_text(tester, 'roster-none'), 'No class on this day.', reason: 'nobody gives one, whatever is chosen');
      expect(_key('roster-show-others'), findsNothing);
      await _tap(tester, _key('roster-previous-day'));
      expect(_key('roster-session-$_yoga'), findsOneWidget);
    },
  );

  for (final size in const [_phone, Size(820, 1180), Size(1280, 900)]) {
    testWidgets('at ${size.width.toInt()}: a day of others only says that the reader gives none, and shows the others', (
      tester,
    ) async {
      await _pump(tester, size: size, givesOtherDay: true);
      expect(tester.widget<SegmentedButton<bool>>(_key('roster-scope')).selected, {true}, reason: 'theirs are chosen');
      expect(_text(tester, 'roster-none'), 'You give no class on this day.');
      expect(_key('roster-session-$_yoga'), findsNothing);
      await _tap(tester, find.text('Show 2 other classes'));
      expect(_key('roster-session-$_yoga'), findsOneWidget);
      expect(_key('roster-session-$_barre'), findsOneWidget);
      expect(tester.widget<SegmentedButton<bool>>(_key('roster-scope')).selected, {false}, reason: 'All is chosen');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the others that could not be read are said, and read again on request', (tester) async {
    final roster = await _pump(tester, size: _phone, givesOtherDay: true, othersUnread: true);
    expect(_text(tester, 'roster-none'), 'You give no class on this day.');
    expect(_key('roster-show-others'), findsNothing);
    expect(_key('read-failure'), findsOneWidget);
    roster.down = false;
    await _tap(tester, find.text('Try again'));
    expect(_key('read-failure'), findsNothing);
    expect(find.text('Show 2 other classes'), findsOneWidget);
  });

  for (final (language, none, others) in const [
    ('de', 'Sie geben an diesem Tag keinen Kurs.', '2 andere Kurse zeigen'),
    ('fr', 'Vous ne donnez aucun cours ce jour-là.', 'Voir les 2 autres cours'),
    ('es', 'Usted no da ninguna clase este día.', 'Ver 2 clases más'),
    ('it', 'In questo giorno non tiene corsi.', 'Mostra altri 2 corsi'),
  ]) {
    testWidgets('in $language, at 390, 820 and 1280, the day of others only', (tester) async {
      for (final width in const [390.0, 820.0, 1280.0]) {
        await _pump(tester, size: Size(width, 900), givesOtherDay: true, language: language);
        expect(find.text(none), findsOneWidget, reason: '$width');
        expect(find.text(others), findsOneWidget, reason: '$width');
        expect(tester.takeException(), isNull, reason: '$width');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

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

  testWidgets('each button of a person names them to a screen reader: the same words stand in every row', (tester) async {
    await _pump(tester, route: Routes.sessionRosterOf(_yoga));
    for (final action in ['Check in', 'Did not come']) {
      expect(find.bySemanticsLabel('$action, Jade Perrin'), findsOneWidget, reason: action);
      expect(find.bySemanticsLabel(action), findsNothing, reason: '$action without a person');
    }
    expect(find.bySemanticsLabel('Undo, Hugo Lambert'), findsOneWidget);
  });

  testWidgets('the cancellation of a class still to come names whose booking it cancels', (tester) async {
    await _pump(tester, route: Routes.sessionRosterOf(_pilates));
    expect(find.bySemanticsLabel(RegExp('^Cancel for the business, .')), findsWidgets);
    expect(find.bySemanticsLabel('Cancel for the business'), findsNothing);
  });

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
    'a closed attendance offers a no-show only "Report a late check-in", which is sent for review and changes nothing yet',
    (tester) async {
      await _pump(tester, route: Routes.sessionRosterOf(_yoga), closed: true);
      expect(_key('roster-late-demo-roster-booking-jade'), findsNothing, reason: 'only a no-show is reported late');
      expect(_key('roster-late-demo-roster-booking-camille'), findsNothing);
      await _tap(tester, _key('roster-late-demo-roster-booking-hugo'));
      expect(
        find.text("Sent for review: Hugo Lambert's late check-in. Nothing changes until it is accepted."),
        findsOneWidget,
      );
      expect(_text(tester, 'roster-state-demo-roster-booking-hugo'), 'Did not come');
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
