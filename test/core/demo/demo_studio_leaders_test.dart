// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Studio Brighton's Pilates Mat on Thursdays is led by three people: Dalia leads it, Emil teaches beside her, and Ada, who
// owns the studio, organises it. The timetable, the class card, the day and the roster name them; the public list names
// only who agreed to be shown; nobody is owed or paid anything more for it.
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/demo/seed/demo_studio_activities.dart' show demoStudioTutorId;
import 'package:deskilo/core/demo/seed/demo_studio_history_seed.dart';
import 'package:deskilo/core/demo/seed/demo_studio_leaders.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/settings/setting_defaults.g.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/sessions/data/in_memory_class_directory.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/providers/class_directory_provider.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_leader_providers.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/demo_classes.dart';
import '../../helpers/screens/demo_studio.dart';

const _ws = demoStudioSpaceId;

List<TimetableEntry> _led(DateTime today) => [
  for (final e in demoSessionTimetable(today)[_ws]!)
    if (e.leaders.length > 1) e,
];

void main() {
  final practitioners = {for (final p in demoSessionPractitioners[_ws]!) p.id: p};

  test('one class a week is led by two teachers who give it and by Ada, who organises it', () {
    final entry = _led(demoDateOf(demoSeedNow)).single;
    expect((entry.weekday, entry.startMinute, entry.practitionerId), (DateTime.thursday, 12 * 60 + 30, 'demo-studio-dalia'));
    expect(
      [for (final l in entry.leaders) (practitioners[l.practitionerId]!.displayName, l.role)],
      [
        ('Dalia Okafor', LeaderRole.teacher),
        ('Emil Brandt', LeaderRole.teacher),
        (DemoPersona.owner.person.name, LeaderRole.organiser),
      ],
    );
    expect(
      sessionLeadersRefusal(
        entry.leaders,
        practitioners: practitioners.values,
        serviceId: entry.serviceId,
        max: SettingDefaults.sessionsMaxLeaders,
        lead: entry.practitionerId,
      ),
      isNull,
    );
    expect(demoPractitionerOf(_ws, DemoPersona.owner.memberId), entry.leaders.last.practitionerId);
  });

  test('Emil and Ada lead nothing else, and their appointments are on another day', () {
    final entry = _led(demoDateOf(demoSeedNow)).single;
    for (final l in entry.leaders.skip(1)) {
      expect(demoSessionTimetable(demoSeedNow)[_ws]!.where((e) => e.practitionerId == l.practitionerId), isEmpty);
    }
    // the appointments of the seed are on a Wednesday
    expect(entry.weekday, isNot(DateTime.wednesday));
  });

  test('it brings no amount with it: no engagement of Ada, none more of Emil, and no class of theirs to pay', () {
    final engaged = demoPractitionerEngagements[_ws]!;
    expect({for (final e in engaged) e.practitionerId}, {'demo-studio-dalia', 'demo-studio-emil', demoStudioTutorId});
    expect(engaged.where((e) => e.practitionerId == 'demo-studio-emil'), hasLength(1));
    final held = demoEngagementSessions(demoDateOf(demoSeedNow))[_ws]!;
    expect(held.map((s) => s.id), isNot(contains(demoStudioLedClassId(demoDateOf(demoSeedNow)))));
  });

  test('its next date is a Thursday to come at 12:30 on the studio clock, whatever day the Demo is opened', () {
    for (var n = 0; n < DateTime.daysPerWeek; n++) {
      final today = DateTime(2026, 12, 14 + n);
      final at = tz.TZDateTime.from(demoStudioLedClassStart(today), workspaceLocationOf(demoStudioZone));
      expect((at.weekday, at.hour, at.minute), (DateTime.thursday, 12, 30));
      final ahead = DateTime(at.year, at.month, at.day).difference(today).inDays;
      expect(ahead, inInclusiveRange(1, DateTime.daysPerWeek));
    }
  });

  testWidgets('Ada finds it on her day, on its roster and on the timetable, each naming the three', (tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final outer = await enterDemoStudio(tester);
    final starts = demoStudioLedClassStart(demoDateOf(demoSeedNow));
    final day = tz.TZDateTime.from(starts, workspaceLocationOf(demoStudioZone)).toIso8601String().substring(0, 10);
    final demo = await pumpDemoStudio(tester, outer, location: '${Routes.sessionRoster}?day=$day');

    const named = 'Teacher: Dalia Okafor\nTeacher: Emil Brandt\nAda Lindqvist, organiser';
    final tile = find.byKey(ValueKey('roster-session-${demoStudioLedClassId(demoDateOf(demoSeedNow))}'));
    expect(tile, findsOneWidget);
    expect(find.descendant(of: tile, matching: find.textContaining(named)), findsOneWidget);
    // one of her own classes, as she organises it
    final roster = demo.read(sessionRosterPortProvider);
    final mine = await roster.day(_ws, from: starts, to: starts.add(const Duration(hours: 1)));
    expect(mine.map((s) => s.id), [demoStudioLedClassId(demoDateOf(demoSeedNow))]);
    expect(demo.read(sessionMaxLeadersProvider(_ws)), greaterThanOrEqualTo(mine.single.leaders.length),
        reason: 'the timetable takes the class as it stands');

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.textContaining(named), findsOneWidget);

    await pumpDemoStudio(tester, outer, location: Routes.sessionTimetable);
    // a phone shows one day of the week
    await tester.tap(find.text('Thu'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dalia Okafor, Emil Brandt and Ada Lindqvist'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the directory names everybody for the studio, and only who agreed for everybody else', (tester) async {
    final outer = await enterDemoStudio(tester);
    final demo = await pumpDemoStudio(tester, outer);
    Future<List<String>> names(ClassDirectory directory) async => [
      for (final c in (await directory.read(0)).items)
        if (c.id == demoStudioLedClassId(demoDateOf(demoSeedNow))) ...c.leaderNames,
    ];

    expect(await names(demo.read(classDirectoryProvider(_ws))), ['Dalia Okafor', 'Emil Brandt', 'Ada Lindqvist']);
    // the same classes as a member reads them
    final public = InMemoryClassDirectory(
      demo.read(sessionBookingPortProvider),
      () => demoSeedNow,
      _ws,
      (_) => 'Studio Brighton',
      () => demoStudioEmilMemberId,
      manager: false,
      audience: ClassAudience.members,
      leadersOf: (id) => id == demoStudioLedClassId(demoDateOf(demoSeedNow)) ? demoStudioThursdayLeaders : const [],
    );
    expect(await names(public), ['Dalia Okafor', 'Emil Brandt']);
    // it is the class of the coming days that is full, with the places the years behind the studio give it
    final session = (await demo.read(sessionBookingPortProvider).upcoming(
      _ws,
      from: demoSeedNow,
      to: demoSeedNow.add(const Duration(days: 8)),
    )).singleWhere((s) => s.id == demoStudioLedClassId(demoDateOf(demoSeedNow)));
    final placed = demoStudioHistory(demoSeedNow).coming.where((c) => c.held.id == session.id && c.waiting == null);
    expect((session.taken, session.capacity, session.practitionerId), (placed.length, 8, 'demo-studio-dalia'));
    expect(placed, hasLength(8));
  });
}
