// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who leads a class, in the timetable's sheet: the first person is one tap, others join in order, a teacher leads,
// whoever does not give the class joins as an organiser, nobody is offered twice, and at the most the choice is gone with
// a sentence. The order changes by the keyboard through buttons that name the person. Another class unchooses the teachers
// who do not give it. Where one person leads a class, and from a server that knows no leaders, the sheet is as it was.
import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/board_finders.dart';
import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../ux/experience_guards.dart' show guardProblems;

Finder _key(String k) => find.byKey(ValueKey('session-timetable-$k'));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

bool _enabled(WidgetTester tester, String key) => tester.widget<IconButton>(_key(key)).onPressed != null;

/// Whether the role chip [key] can be chosen.
bool _choosable(WidgetTester tester, String key) => tester.widget<ChoiceChip>(_key(key)).onSelected != null;

/// A timetable of a server that knows one practitioner per class.
class _OlderTimetable extends InMemorySessionTimetable {
  _OlderTimetable({required super.today, required super.location, required super.entries});

  /// The last entry saved, as it was sent.
  TimetableEntryDraft? sent;

  @override
  Future<EntryLeaders?> leadersOf(String workspaceId, String entryId, {DateTime? on}) async => null;

  @override
  Future<TimetableSaved> saveEntry(String workspaceId, TimetableEntryDraft draft, {String? id, int? expectedRevision}) {
    sent = draft;
    return super.saveEntry(workspaceId, draft, id: id, expectedRevision: expectedRevision);
  }
}

/// A timetable whose leaders are answered only when [answer] is.
class _SlowTimetable extends InMemorySessionTimetable {
  _SlowTimetable({required super.today, required super.location, required super.entries});

  final answer = Completer<void>();

  @override
  Future<EntryLeaders?> leadersOf(String workspaceId, String entryId, {DateTime? on}) async {
    await answer.future;
    return super.leadersOf(workspaceId, entryId, on: on);
  }
}

typedef _Make = InMemorySessionTimetable Function(Map<String, List<TimetableEntry>> entries);

InMemorySessionTimetable _usual(Map<String, List<TimetableEntry>> entries) =>
    InMemorySessionTimetable(today: () => DateTime(2026, 3, 2), location: () => tz.UTC, entries: entries);

typedef _Page = ({InMemorySessionTimetable timetable, String yoga, String pilates});

/// The timetable's page: Ana gives Yoga and Pilates, Ben gives Yoga, Tom gives nothing. [max] people lead a class;
/// [held] are the leaders of a Yoga class already on it.
Future<_Page> _pump(
  WidgetTester tester, {
  int max = 6,
  List<SessionLeader>? held,
  Size size = const Size(1440, 1000),
  _Make make = _usual,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  Future<String> offer(String name) async {
    final made = await money.commercialTerms.createService(
      'ws-1',
      name: name,
      priceCents: 1500,
      details: const ServiceDetails(durationMinutes: 60),
    );
    await money.commercialTerms.updateService(
      made.id,
      const ServiceChange(session: ServiceSessionFacts(offeredAs: ServiceOffer.klass, usualCapacity: 12)),
    );
    return made.id;
  }

  final yoga = await offer('Yoga');
  final pilates = await offer('Pilates');
  final resources = InMemorySessionResources(
    offered: (_, _) async => true,
    rooms: {
      'ws-1': const [SessionRoom(id: 'room-1', name: 'Studio 1', capacity: 14)],
    },
    practitioners: {
      'ws-1': [
        SessionPractitioner(id: 'ana', displayName: 'Ana', serviceIds: {yoga, pilates}),
        SessionPractitioner(id: 'ben', displayName: 'Ben', serviceIds: {yoga}),
        const SessionPractitioner(id: 'tom', displayName: 'Tom'),
      ],
    },
  );
  final timetable = make({
    'ws-1': [
      if (held != null)
        TimetableEntry(
          id: 'held',
          serviceId: yoga,
          practitionerId: held.leadId!,
          leaders: held,
          roomId: 'room-1',
          weekday: DateTime.monday,
          startMinute: 9 * 60,
          durationMinutes: 60,
          capacity: 12,
          validFrom: DateTime(2026, 3, 2),
        ),
    ],
  })
    ..practitioners = resources.practitioners
    ..maxLeaders = (_) => max;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, sessionResources: resources, sessionTimetable: timetable),
        enabledFeaturesSyncProvider.overrideWithValue(
          // filming is off: these pages are read with the true names
          WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
        ),
        sessionMaxLeadersProvider.overrideWith((ref, _) => max),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/sessions/timetable'));
  await tester.pumpAndSettle();
  return (timetable: timetable, yoga: yoga, pilates: pilates);
}

/// The sheet of a new Yoga class, with [people] added in turn.
Future<_Page> _new(WidgetTester tester, List<String> people, {int max = 6}) async {
  final page = await _pump(tester, max: max);
  await pressBoardTool(tester, 'new');
  await _tap(tester, _key('service-${page.yoga}'));
  for (final id in people) {
    await _tap(tester, _key('practitioner-$id'));
  }
  return page;
}

Future<List<SessionLeader>> _saved(_Page page) async => (await page.timetable.entries('ws-1')).single.leaders;

/// Opens the sheet of the class the page holds.
Future<void> _openHeld(WidgetTester tester, {bool settle = true}) async {
  await tester.tap(boardItem('held'));
  if (settle) {
    await tester.pumpAndSettle();
    return;
  }
  // the progress of the read never settles
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('the first person is one tap; others join in order, and whoever moves to the front leads', (tester) async {
    final page = await _new(tester, []);
    expect(find.text('Teachers and organisers'), findsOneWidget);
    expect(_key('practitioner-tom'), findsNothing, reason: 'Tom does not give Yoga, and a teacher comes first');
    await _tap(tester, _key('practitioner-ana'));
    await _tap(tester, _key('practitioner-ben'));
    expect(find.text('Tom as organiser'), findsOneWidget);
    await _tap(tester, _key('practitioner-tom'));
    expect(_key('leader-ana-leads'), findsOneWidget);

    await _tap(tester, _key('leader-ben-up'));
    expect(_key('leader-ben-leads'), findsOneWidget);
    await _tap(tester, _key('room-room-1'));
    await _tap(tester, _key('save'));
    expect(await _saved(page), const [
      SessionLeader('ben'),
      SessionLeader('ana'),
      SessionLeader('tom', role: LeaderRole.organiser),
    ]);
    expect((await page.timetable.entries('ws-1')).single.practitionerId, 'ben');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a teacher leads: an organiser never comes first, and the only teacher stays one', (tester) async {
    await _new(tester, ['ana', 'tom']);
    expect(_enabled(tester, 'leader-tom-up'), isFalse);
    expect(_enabled(tester, 'leader-ana-down'), isFalse);
    expect(_choosable(tester, 'leader-tom-teacher'), isFalse, reason: 'Tom does not give Yoga');
    expect(_choosable(tester, 'leader-ana-organiser'), isFalse, reason: 'nobody else would teach');

    await _tap(tester, _key('practitioner-ben'));
    await _tap(tester, _key('leader-ana-organiser'));
    expect(_key('leader-ben-leads'), findsOneWidget, reason: 'the other teacher takes the lead');
    await _tap(tester, _key('leader-ben-out'));
    await _tap(tester, _key('save'));
    expect(find.text('A class is led by a teacher. Put a teacher first.'), findsOneWidget);
  });

  testWidgets('nobody is offered twice; at the most the choice is gone and the sheet says how many', (tester) async {
    await _new(tester, ['ana'], max: 2);
    expect(_key('practitioner-ana'), findsNothing);
    await _tap(tester, _key('practitioner-ben'));
    expect(_key('practitioner-chips'), findsNothing);
    expect(find.descendant(of: _key('practitioner-group'), matching: find.text('At most 2 people lead a class here.')), findsOneWidget);
    await _tap(tester, _key('leader-ana-out'));
    expect(_key('practitioner-ana'), findsOneWidget);
    expect(_key('leader-ben-leads'), findsOneWidget);
  });

  testWidgets('another class unchooses the teachers who do not give it; the organisers stay', (tester) async {
    final page = await _new(tester, ['ben', 'tom']);
    await _tap(tester, _key('service-${page.pilates}'));
    expect(_key('leader-ben'), findsNothing);
    expect(_key('leader-tom'), findsOneWidget);
    await _tap(tester, _key('practitioner-ana'));
    expect(_key('leader-ana-leads'), findsOneWidget, reason: 'a teacher joins at the front');
  });

  testWidgets('the order changes by the keyboard, through buttons that name the person', (tester) async {
    final semantics = tester.ensureSemantics();
    await _new(tester, ['ana', 'ben']);
    final up = _key('leader-ben-up');
    expect(find.byTooltip('Move Ben up'), findsOneWidget);
    expect(find.byTooltip('Move Ana down'), findsOneWidget);
    expect(find.byTooltip('Take Ana out'), findsOneWidget);
    Focus.of(tester.element(find.descendant(of: up, matching: find.byType(Icon)))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_key('leader-ben-leads'), findsOneWidget);
    expect(_enabled(tester, 'leader-ben-up'), isFalse);
    expect(tester.getSemantics(up).flagsCollection.isEnabled, Tristate.isFalse);
    semantics.dispose();
  });

  testWidgets('it holds on a phone with large text', (tester) async {
    await _pump(
      tester,
      size: const Size(390, 844),
      held: const [SessionLeader('ana'), SessionLeader('ben'), SessionLeader('tom', role: LeaderRole.organiser)],
    );
    await _openHeld(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    for (final id in ['ana', 'tom']) {
      await Scrollable.ensureVisible(tester.element(_key('leader-$id-out')), alignment: 0.5);
      await tester.pump();
      expect(guardProblems(tester, width: 390), isEmpty);
    }
  });

  testWidgets('a held class shows who leads it, by the name read with it when somebody is no longer listed', (tester) async {
    await _pump(
      tester,
      held: const [SessionLeader('ana'), SessionLeader('zoe', role: LeaderRole.organiser, name: 'Zoe')],
    );
    await _openHeld(tester);
    expect(find.text('Zoe'), findsOneWidget);
    expect(find.byTooltip('Take Zoe out'), findsOneWidget);
  });

  testWidgets('nothing is saved before who leads a held class is read', (tester) async {
    late _SlowTimetable slow;
    final page = await _pump(
      tester,
      held: const [SessionLeader('ana'), SessionLeader('tom', role: LeaderRole.organiser)],
      make: (entries) =>
          slow = _SlowTimetable(today: () => DateTime(2026, 3, 2), location: () => tz.UTC, entries: entries),
    );
    await _openHeld(tester, settle: false);
    expect(_key('practitioner-group'), findsNothing, reason: 'still reading');
    await tester.tap(_key('save'));
    await tester.pump(const Duration(seconds: 1));
    expect((await page.timetable.entries('ws-1')).single.revision, 1, reason: 'the save waits for the leaders');
    slow.answer.complete();
    await tester.pumpAndSettle();
    expect((await _saved(page)).map((l) => l.practitionerId), ['ana', 'tom'], reason: 'nobody was lost');
  });

  testWidgets('what the server refuses about the leaders is said beside them', (tester) async {
    final page = await _new(tester, ['ana', 'ben']);
    page.timetable.maxLeaders = (_) => 1;
    await _tap(tester, _key('room-room-1'));
    await _tap(tester, _key('save'));
    expect(_key('practitioner-error'), findsOneWidget);
    expect(find.descendant(of: _key('practitioner-error'), matching: find.byType(Text)), findsOneWidget);
    expect(await page.timetable.entries('ws-1'), isEmpty);
  });

  testWidgets('where one person leads a class the sheet is as it was', (tester) async {
    final page = await _new(tester, ['ben'], max: 1);
    expect(find.text('Teachers and organisers'), findsNothing);
    expect(tester.widget<ChoiceChip>(_key('practitioner-ben')).selected, isTrue);
    await _tap(tester, _key('practitioner-ana'));
    await _tap(tester, _key('room-room-1'));
    await _tap(tester, _key('save'));
    expect((await page.timetable.entries('ws-1')).single.practitionerId, 'ana');
  });

  testWidgets('a server that knows no leaders gets the practitioner alone', (tester) async {
    late _OlderTimetable older;
    await _pump(
      tester,
      held: const [SessionLeader('ana')],
      make: (entries) =>
          older = _OlderTimetable(today: () => DateTime(2026, 3, 2), location: () => tz.UTC, entries: entries),
    );
    await _openHeld(tester);
    expect(find.text('Teachers and organisers'), findsNothing);
    await _tap(tester, _key('practitioner-ben'));
    await _tap(tester, _key('save'));
    expect(older.sent!.practitionerId, 'ben');
    expect(older.sent!.leaders, isNull);
    expect(older.sent!.toPayload().containsKey('leaders'), isFalse);
    expect(tester.takeException(), isNull);
  });
}
