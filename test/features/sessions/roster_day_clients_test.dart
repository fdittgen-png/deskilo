// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The list of the day names the client of each appointment, in one read for the whole day, for whoever may read the bookings
// of the business; a class keeps its counts. Somebody without that right, and a read of the names that failed, leave the
// list as it is.
import 'package:deskilo/features/sessions/domain/appointment_clients.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/presentation/session_roster_day_list.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

RosterDaySession _session(String id, {required int capacity, required int booked}) => RosterDaySession(
  id: id,
  startsAt: kTestNow.toUtc(),
  endsAt: kTestNow.add(const Duration(hours: 1)).toUtc(),
  state: RosterSessionState.scheduled,
  service: 'Service $id',
  practitioner: 'Léa',
  capacity: capacity,
  booked: booked,
  attended: 0,
);

/// A day with two appointments taken, one free and a class.
class _Day implements SessionRosterPort {
  @override
  Future<List<RosterDaySession>> day(String workspaceId, {required DateTime from, required DateTime to, bool mine = true}) async => [
    _session('a-1', capacity: 1, booked: 1),
    _session('a-2', capacity: 1, booked: 1),
    _session('a-3', capacity: 1, booked: 0),
    _session('c-1', capacity: 8, booked: 3),
  ];

  @override
  Object? noSuchMethod(Invocation invocation) => throw UnimplementedError('only the day is read');
}

class _Clients implements AppointmentClientsPort {
  _Clients({this.fails = false});

  final bool fails;
  final asked = <List<String>>[];

  @override
  Future<Map<String, AppointmentClient>> clientsOf(String workspaceId, List<String> sessionIds) async {
    asked.add(sessionIds);
    if (fails) throw StateError('no answer');
    return {'a-1': (memberId: 'm-anna', name: null), 'a-2': (memberId: 'm-none', name: 'Bruno')};
  }
}

Future<void> _pump(WidgetTester tester, _Clients clients, {List<Override> more = const []}) async {
  await pumpApp(
    tester,
    Material(
      child: SingleChildScrollView(
        child: RosterDayList(workspaceId: 'ws-1', day: DateUtils.dateOnly(kTestNow), mine: false, onShowAll: () {}),
      ),
    ),
    overrides: [
      ...standardTestOverrides(sessionRoster: _Day()),
      appointmentClientsPortProvider.overrideWithValue(clients),
      memberNamesProvider.overrideWith((ref) async => {'m-anna': 'Anna Weber'}),
      ...more,
    ],
  );
  await tester.pumpAndSettle();
}

Finder _row(String id, String text) =>
    find.descendant(of: find.byKey(ValueKey('roster-session-$id')), matching: find.textContaining(text));

void main() {
  testWidgets('an appointment shows who comes, read once for the day; a class keeps its counts', (tester) async {
    final handle = tester.ensureSemantics();
    final clients = _Clients();
    await _pump(tester, clients);
    expect(_row('a-1', 'Anna Weber'), findsOneWidget);
    expect(_row('a-2', 'Bruno'), findsOneWidget);
    expect(clients.asked, [['a-1', 'a-2']]);
    expect(_row('c-1', '3 booked of 8 places'), findsOneWidget);
    expect(_row('a-1', 'of 1 place'), findsNothing);
    expect(_row('a-3', 'of 1 place'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Service a-1.*Anna Weber')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('without the right to the bookings no name is asked for or shown', (tester) async {
    final clients = _Clients();
    await _pump(tester, clients, more: [myPermissionsProvider.overrideWithValue({WorkspacePermission.viewRoster})]);
    expect(clients.asked, isEmpty);
    expect(find.textContaining('Anna Weber'), findsNothing);
    expect(_row('a-1', 'Service a-1'), findsOneWidget);
  });

  testWidgets('names that could not be read leave the day on show', (tester) async {
    await _pump(tester, _Clients(fails: true));
    expect(_row('a-1', 'Service a-1'), findsOneWidget);
    expect(find.textContaining('Anna Weber'), findsNothing);
  });
}
