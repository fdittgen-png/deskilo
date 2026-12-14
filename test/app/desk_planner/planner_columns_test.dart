// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4837 -- the week planner at a desk width: a week of every room that does not fit shows one room at a time (the busiest by
// default, any other or all of them from the strip above the grid, kept in the address by the room's id), every day of the
// week stays on screen, a class is moved with the draft beside the grid and the move discarded leaves it where it was. With no
// change in the draft the panel says how many classes are published on the days shown, apart from the draft. A class counts on
// its business date across a change of daylight saving time, and the page holds in French, 24-hour times, at a large text size.
import 'package:deskilo/app/desk_planner/desk_planner_draft.dart';
import 'package:deskilo/app/desk_planner/desk_planner_edits.dart';
import 'package:deskilo/app/desk_planner/desk_planner_page.dart';
import 'package:deskilo/app/desk_planner/planner_column_pick.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/providers/session_plan_providers.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/screens/desk_calendar.dart';

const _tuesday = 'demo-timetable-yoga-tuesday';

DateTime _monday() {
  final d = DateTime.parse(demoToday()).add(const Duration(days: 7));
  return DateTime(d.year, d.month, d.day - (d.weekday - 1));
}

String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
Finder _dayHeader(DateTime d) => find.byKey(ValueKey('planner-day-${d.year}-${d.month}-${d.day}'));
Finder _block(String entry, DateTime on) => find.byKey(ValueKey('planner-session-$entry@${_iso(on)}'));
final Finder _roomChips = find.byWidgetPredicate(
  (w) => w is ChoiceChip && w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('planner-col-') && w.key != const ValueKey('planner-col-all'),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

PlannedSession _session(String id, DateTime at, {PlannedSessionState state = PlannedSessionState.scheduled, String? room = 'r1'}) => PlannedSession(
  id: id,
  serviceId: 's',
  serviceName: 'Yoga',
  practitionerId: 'p',
  roomId: room,
  startsAt: at,
  endsAt: at.add(const Duration(hours: 1)),
  capacity: 10,
  state: state,
);

void main() {
  group('the columns shown', () {
    const a = PlanColumn(id: 'r1', name: 'Studio');
    const b = PlanColumn(id: 'r2', name: 'Cabine');
    const online = PlanColumn(id: null, name: '');
    const all = [a, b, online];

    test('all of them when the week fits, or when all are asked for', () {
      expect(plannerShownColumns(all, null, fits: true), all);
      expect(plannerShownColumns(all, plannerAllColumns, fits: false), all);
    });

    test('the one named, by its id or as online', () {
      expect(plannerShownColumns(all, 'r2', fits: true), [b]);
      expect(plannerShownColumns(all, plannerOnlineColumn, fits: false), [online]);
    });

    test('when the week does not fit, the busiest, the first of equals; a name no column has reads as none', () {
      expect(plannerShownColumns(all, null, fits: false, held: const {'r2': 3, 'r1': 1}), [b]);
      expect(plannerShownColumns(all, 'gone', fits: false), [a]);
    });

    test('the load counts each class in its column, online by its word', () {
      final t = DateTime.utc(2026, 12, 14, 9);
      expect(plannerColumnLoad([_session('1', t), _session('2', t, room: null), _session('3', t)], PlanColumnSource.rooms), {'r1': 2, plannerOnlineColumn: 1});
    });
  });

  group('the classes published on the days shown', () {
    DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);
    final mon = DateTime(2026, 12, 14);
    final days = [for (var i = 0; i < 7; i++) DateTime(2026, 12, 14 + i)];

    test('every class that stands on those days; cancelled, expired and other days are not counted', () {
      final sessions = [
        _session('1', mon.add(const Duration(hours: 9))),
        _session('2', mon.add(const Duration(days: 2, hours: 18)), state: PlannedSessionState.heldForPayment),
        _session('3', mon.add(const Duration(days: 3)), state: PlannedSessionState.cancelled),
        _session('4', mon.add(const Duration(days: 4)), state: PlannedSessionState.expired),
        _session('5', mon.add(const Duration(days: 9))),
      ];
      expect(plannerPublishedOn(sessions, days, dayOf), 2);
    });

    test('across the change to summer time a class counts on its business date, not its UTC one', () {
      WorkspaceTime.install('Europe/Paris');
      addTearDown(WorkspaceTime.reset);
      // the week of Monday 23 March 2026: the clocks go forward at 02:00 on Sunday 29 March
      final week = [for (var i = 0; i < 7; i++) DateTime(2026, 3, 23 + i)];
      final sessions = [
        // 00:30 on Sunday 29 March in Paris, still the 28th in UTC
        _session('sun', DateTime.utc(2026, 3, 28, 23, 30)),
        // 03:30 summer time on Sunday 29 March, after the change
        _session('after', DateTime.utc(2026, 3, 29, 1, 30)),
        // 00:30 summer time on Monday 30 March, still the 29th in UTC: the next week
        _session('next', DateTime.utc(2026, 3, 29, 22, 30)),
        // 00:30 on Monday 23 March in Paris, the 22nd in UTC: this week
        _session('first', DateTime.utc(2026, 3, 22, 23, 30)),
      ];
      expect(plannerPublishedOn(sessions, week, WorkspaceTime.dateOf), 3);
    });

    test('none, when every class of the week is cancelled', () {
      expect(plannerPublishedOn([_session('1', mon, state: PlannedSessionState.cancelled)], days, dayOf), 0);
    });

    testWidgets('the empty draft says the published count apart from the draft, and Copy last week stays', (tester) async {
      Future<void> panel(int published, Locale locale) => pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => PlannerDraftPanel(
              workspaceId: 'ws-1',
              draft: null,
              words: PlanChangeWords(l10n: context.l10n, format: appFormatOf(context), services: const {}, entries: const {}),
              published: published,
              copy: (from: mon, to: mon, entries: const [], wall: (dateOf: dayOf, minuteOf: (t) => t.hour * 60 + t.minute)),
            ),
          ),
        ),
        locale: locale,
      );
      await panel(0, const Locale('en'));
      expect(find.text(AppLocalizationsEn().sessionPlannerPublishedCount(0)), findsOneWidget);
      expect(find.text(AppLocalizationsEn().sessionPlannerDraftEmpty), findsOneWidget);
      expect(find.byKey(const ValueKey('planner-copy-week')), findsOneWidget);
      await panel(3, const Locale('fr'));
      expect(find.text(AppLocalizationsFr().sessionPlannerPublishedCount(3)), findsOneWidget);
    });
  });

  group('the week at 1440 x 900', () {
    Future<void> open(WidgetTester tester) async {
      await pumpDeskCalendar(tester, query: '?board=sessions&day=${_iso(_monday())}');
      await _settle(tester);
    }

    testWidgets('every room does not fit: the busiest is shown, Sunday is on screen, and the strip offers all and each room', (tester) async {
      await open(tester);
      expect(find.byType(PlannerColumnPick), findsOneWidget);
      expect(_roomChips, findsAtLeastNWidgets(2), reason: 'the Demo plans two rooms or more');
      final sunday = _monday().add(const Duration(days: 6));
      expect(_dayHeader(sunday), findsOneWidget);
      expect(tester.getBottomRight(_dayHeader(sunday)).dx, lessThanOrEqualTo(1440), reason: 'the whole week is on screen');
      expect(_block(_tuesday, _monday().add(const Duration(days: 1))), findsOneWidget, reason: 'the busiest room holds the yoga');

      await tester.tap(find.byKey(const ValueKey('planner-col-all')));
      await _settle(tester);
      expect(locationOf(tester), contains('col=all'));
      final chip = tester.widget<ChoiceChip>(_roomChips.last);
      await tester.tap(_roomChips.last);
      await _settle(tester);
      expect(locationOf(tester), contains('col=${(chip.key! as ValueKey<String>).value.substring('planner-col-'.length)}'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a class moved stays in the draft beside the grid; discarded, it is where it was', (tester) async {
      await open(tester);
      final tue = _monday().add(const Duration(days: 1));
      final wed = _monday().add(const Duration(days: 2));
      final before = tester.getTopLeft(_block(_tuesday, tue));
      final dx = tester.getTopLeft(_dayHeader(wed)).dx - tester.getTopLeft(_dayHeader(tue)).dx;
      await tester.drag(_block(_tuesday, tue), Offset(dx, 0));
      await _settle(tester);
      final scope = ProviderScope.containerOf(tester.element(find.byType(DeskPlannerPage)));
      expect((await scope.read(sessionChangeSetPortProvider).draft('ws-1'))!.changes, hasLength(1));
      final draft = tester.getTopLeft(find.byKey(const ValueKey('planner-draft')));
      expect(draft.dx, greaterThan(tester.getTopLeft(_dayHeader(tue)).dx), reason: 'the draft stands beside the grid');
      expect(tester.getBottomRight(_dayHeader(_monday().add(const Duration(days: 6)))).dx, lessThanOrEqualTo(draft.dx + 1), reason: 'Sunday is not under the draft');

      await tester.tap(find.byKey(const ValueKey('planner-discard')));
      await _settle(tester);
      expect(tester.getTopLeft(_block(_tuesday, tue)), before, reason: 'the class is where it was');
      expect(tester.takeException(), isNull);
    });

    testWidgets('in French at a large text size the page holds and its times read on the 24-hour clock', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('fr', 'FR')];
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await open(tester);
      expect(find.byType(DeskPlannerPage), findsOneWidget);
      expect(find.textContaining(RegExp(r'\d(:\d\d)?\s?(AM|PM)\b')), findsNothing, reason: 'French times read on the 24-hour clock');
      expect(find.textContaining(RegExp(r'\b(1[3-9]|2[0-3]):[0-5]\d\b')), findsWidgets, reason: 'an afternoon hour reads as 13:00 to 23:59');
      expect(tester.takeException(), isNull);
    });

    testWidgets('at 390 the planner opens without an overflow', (tester) async {
      await pumpDeskCalendar(tester, size: const Size(390, 844), query: '?board=sessions&day=${_iso(_monday())}');
      await _settle(tester);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the strip holds long German names at a large text size in the dark', (tester) async {
    const columns = [
      PlanColumn(id: 'r1', name: 'Großer Bewegungsraum im Obergeschoss'),
      PlanColumn(id: 'r2', name: 'Behandlungskabine Nummer zwei'),
      PlanColumn(id: null, name: ''),
    ];
    await pumpApp(
      tester,
      Theme(
        data: ThemeData.dark(),
        child: Scaffold(body: PlannerColumnPick(columns: columns, shown: const [PlanColumn(id: 'r1', name: '')], onPick: (_) {})),
      ),
      locale: const Locale('de'),
      size: const Size(1440, 900),
      textScale: 2,
    );
    await tester.pump();
    expect(find.text(AppLocalizationsDe().sessionPlannerAllColumns), findsOneWidget);
    expect(find.text(AppLocalizationsDe().sessionPlannerOnline), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
