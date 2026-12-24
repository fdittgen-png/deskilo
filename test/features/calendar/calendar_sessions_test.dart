// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 -- a person's classes are in their calendar: the kind `session` that calendar_items answers (1085) is read with
// its class, room, time and the way it opens (the timetable for who runs it, the classes for whoever booked it), and the
// Demo's calendar holds the classes its persona booked or waits for, never a cancelled one.
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/core/calendar/class_role.dart';
import 'package:deskilo/core/demo/data/calendar_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/calendar/presentation/screens/calendar_hub_screen.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../projects/projects_fixture.dart' show en, settle;

/// Today's class at 09:00 UTC, led by the person as its organiser.
final _led = CalendarItem(
  kind: CalendarKind.session,
  id: 's-1',
  at: DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, 9),
  until: DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, 10),
  memberId: 'member-1',
  title: 'Yoga',
  status: 'scheduled',
  role: ClassRole.organiser,
  link: const SessionLink('s-1', roster: true),
);

void main() {
  for (final (name, size) in [('phone', const Size(390, 1600)), ('desk', const Size(1280, 1000))]) {
    testWidgets('on a $name a class the person organises says so, and a tap opens who comes to it', (tester) async {
      final opened = <String>[];
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const CalendarHubScreen()),
          GoRoute(
            path: Uri.parse(Routes.sessionRosterOf('s-1')).path,
            builder: (_, state) {
              opened.add(state.uri.toString());
              return const SizedBox();
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await pumpApp(
        tester,
        null,
        router: router,
        size: size,
        locale: const Locale('en'),
        overrides: [
          ...standardTestOverrides(calendar: FakeCalendarRepository()..items.add(_led)),
          enabledFeaturesSyncProvider.overrideWithValue({
            WorkspaceFeature.calendarHub,
            WorkspaceFeature.calendarViews,
            WorkspaceFeature.sessions,
          }),
        ],
      );
      await settle(tester);
      final row = find.byKey(const ValueKey('calendar-item-s-1'));
      expect(find.descendant(of: row, matching: find.textContaining(en.calendarSessionYouOrganise)), findsOneWidget);
      await tester.tap(row);
      await settle(tester);
      expect(opened.toSet(), {Routes.sessionRosterOf('s-1')});
    });
  }

  test('a class the person leads carries the role, and opens its roster without the right to the services', () {
    CalendarItem row(Map<String, Object?> link, String? role) => CalendarItem.fromRow({
      'kind': 'session', 'id': 's-1', 'at': '2030-03-04T08:00:00Z', 'title': 'Yoga', 'status': 'scheduled', 'role': role, 'link': link,
    });
    final led = row({'type': 'session', 'id': 's-1', 'roster': true}, 'organiser');
    expect(led.role, ClassRole.organiser);
    expect(led.link, isA<SessionLink>().having((l) => l.roster, 'roster', isTrue).having((l) => l.staff, 'staff', isFalse));
    final managed = row({'type': 'timetable', 'id': 's-1'}, 'teacher');
    expect(managed.role, ClassRole.teacher);
    expect(managed.link, isA<SessionLink>().having((l) => l.roster, 'roster', isFalse).having((l) => l.staff, 'staff', isTrue));
    expect(row({'type': 'session', 'id': 's-1'}, null).role, isNull, reason: 'a class only booked');
  });

  test('a class row is read as the server writes it', () {
    final booked = CalendarItem.fromRow({
      'kind': 'session',
      'id': 'b-1',
      'at': '2030-03-04T08:00:00Z',
      'until': '2030-03-04T09:00:00Z',
      'member_id': 'm-2',
      'title': 'Yoga',
      'body': 'Studio 1',
      'status': 'booked',
      'link': {'type': 'session', 'id': 's-1'},
    });
    expect(booked.kind, CalendarKind.session);
    expect(booked.kind.group, CalendarGroup.bookings);
    expect(booked.kind.isMoney, isFalse);
    expect(booked.title, 'Yoga');
    expect(booked.body, 'Studio 1');
    expect(booked.until, DateTime.utc(2030, 3, 4, 9));
    expect(
      booked.link,
      isA<SessionLink>()
          .having((l) => l.staff, 'staff', isFalse)
          .having((l) => l.id, 'id', 's-1'),
    );

    final scheduled = CalendarItem.fromRow({
      'kind': 'session',
      'id': 's-1',
      'at': '2030-03-04T08:00:00Z',
      'member_id': 'm-1',
      'title': 'Yoga',
      'link': {'type': 'timetable', 'id': 's-1'},
    });
    expect(
      scheduled.link,
      isA<SessionLink>().having((l) => l.staff, 'staff', isTrue),
      reason: 'who runs the class opens the timetable',
    );
    expect(CalendarKind.fromWire('session'), CalendarKind.session);
  });

  test('the Demo calendar holds the classes its persona booked or waits for, never a cancelled one', () async {
    final fixture = DemoFixture.build();
    final today = fixture.seededAt;
    final page = await fixture.calendar.fetchItems(
      'ws-1',
      CalendarQuery(
        from: DateTime(today.year, today.month, today.day),
        to: DateTime(today.year, today.month, today.day + 15),
        kinds: {CalendarKind.session},
      ),
    );
    final classes = page.items;
    expect(
      classes,
      isNotEmpty,
      reason: 'the persona booked classes in the next two weeks',
    );
    expect(classes.every((i) => i.kind == CalendarKind.session), isTrue);
    expect(classes.map((i) => i.status), isNot(contains('cancelled')));
    expect(classes.map((i) => i.status), containsAll(['booked', 'waiting']));
    expect(
      classes.every((i) => i.title.isNotEmpty && i.link is SessionLink),
      isTrue,
    );
    expect(fixture.calendar, isA<FakeCalendarRepository>());
  });
}
