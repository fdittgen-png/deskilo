// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The surfaces whoever teaches or treats opens: the timetable, the rooms and the practitioners. The administrator walks, who
// is a practitioner of the business too.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';

import 'role_walk_kit.dart';

const Walker _walker = (persona: DemoPersona.admin, space: 'pezenas', signedIn: true);

/// Every room with what its form holds.
Future<List<String>> _rooms(RoleApp app) async => [
  for (final r in await app.app.read(sessionResourceRepositoryProvider).rooms(app.workspace.id))
    '${r.id} ${r.name} ${r.kind} ${r.capacity}',
];

/// Every practitioner with what their form holds.
Future<List<String>> _people(RoleApp app) async => [
  for (final p in await app.app.read(sessionResourceRepositoryProvider).practitioners(app.workspace.id))
    '${p.id} ${p.displayName} ${p.publicLines}',
];

/// The timetable and how far ahead it is planned.
Future<List<String>> _timetable(RoleApp app) async {
  final timetable = app.app.read(sessionTimetableRepositoryProvider);
  return [
    '${await timetable.weeksAhead(app.workspace.id)}',
    for (final e in await timetable.entries(app.workspace.id)) '${e.id} ${e.serviceId} ${e.roomId} ${e.weekday}',
  ];
}

/// What the role walks.
final practitionerWalks = [
  SurfaceWalk(
    'how far ahead classes are planned',
    row: 'lib/features/sessions/presentation/session_timetable_editor.dart::TimetableEditor.openWeeks::showScopedFormSheet>-',
    page: '/sessions/timetable',
    taps: const ['session-timetable-weeks'],
    facts: (app) async => (await _timetable(app)).take(1).toList(),
    last: 'session-timetable-weeks-save',
    leave: 'form-sheet-cancel',
    type: const {'session-timetable-weeks-field': '3'},
    store: _timetable,
  ),
  SurfaceWalk(
    'a class of the week',
    row: 'lib/features/sessions/presentation/session_timetable_editor.dart::TimetableEditor.open::showScopedFormSheet>TimetableBookedNote',
    page: '/sessions/timetable',
    // a phone shows one day at a time
    taps: const ['?text:Tue', 'entry:demo-timetable-yoga-tuesday'],
    facts: (app) async => [
      for (final p in await app.app.read(sessionResourceRepositoryProvider).rooms(app.workspace.id))
        if (!p.retired) p.name,
    ],
    last: 'session-timetable-save',
    leave: 'form-sheet-cancel',
    store: _timetable,
  ),
  SurfaceWalk(
    'a new room',
    row: 'lib/features/sessions/presentation/session_rooms_screen.dart::SessionRoomEditor.open::showAppFormSheet>SessionRoomKindField',
    page: '/sessions/rooms',
    taps: const ['session-room-add'],
    facts: (app) async => ['line:${SessionResourceLimits.minCapacity}'],
    last: 'session-room-save',
    leave: 'form-sheet-cancel',
    type: const {'session-room-name': 'Not kept'},
    store: _rooms,
  ),
  SurfaceWalk(
    'a room with its capacity',
    row: 'lib/features/sessions/presentation/session_rooms_screen.dart::SessionRoomEditor.open::showAppFormSheet>SessionRoomKindField',
    page: '/sessions/rooms',
    taps: const ['session-room-open-demo-class-room-studio'],
    facts: (app) async {
      final all = await app.app.read(sessionResourceRepositoryProvider).rooms(app.workspace.id);
      final room = all.firstWhere((r) => r.id == 'demo-class-room-studio');
      return [room.name, room.kind, 'line:${room.capacity}'];
    },
    last: 'session-room-save',
    leave: 'form-sheet-cancel',
    type: const {'session-room-capacity': '3'},
    store: _rooms,
  ),
  SurfaceWalk(
    'a practitioner',
    row: 'lib/features/sessions/presentation/session_practitioners_screen.dart::_Editor.open::showAppFormSheet>PractitionerHoursFields',
    page: '/sessions/practitioners',
    taps: const ['session-practitioner-open-demo-practitioner-ines'],
    facts: (app) async {
      final all = await app.app.read(sessionResourceRepositoryProvider).practitioners(app.workspace.id);
      final ines = all.firstWhere((p) => p.id == 'demo-practitioner-ines');
      return [ines.displayName, ines.publicLines];
    },
    last: 'session-practitioner-save',
    leave: 'form-sheet-cancel',
    store: _people,
  ),
];

/// Declares the tests of the role. They run from the test file of the same name, because the coverage test reads the table
/// above and a test file must not import another one.
void walkPractitioner() => walkRole(
  'practitioner',
  _walker,
  practitionerWalks,
  writes: const [
    SurfaceWrite(
      'a room added is the same from the master data',
      page: '/sessions/rooms',
      open: ['session-room-add'],
      type: {'session-room-name': 'Salle du Canal', 'session-room-capacity': '7'},
      save: 'session-room-save',
      store: _rooms,
      listed: ['Salle du Canal'],
      secondPage: '/settings/master-data',
      reopen: ['master-data-card-sessionRooms', 'session-room-open-{id}'],
      detail: ['Salle du Canal', '7'],
    ),
  ],
);
