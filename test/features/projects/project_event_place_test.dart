// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The place of an event: sent for an event alone, read back, said on its line and in the calendar, and taken into the note of the time
// the event becomes.
import 'package:deskilo/app/projects_calendar.dart';
import 'package:deskilo/features/projects/application/project_refusal.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/member_time.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/presentation/project_editor_state.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// The day of the event of every case here.
final _day = DateTime.utc(2026, 5, 12);

/// A site meeting on that day at half past two, in [place] where one is named.
Map<String, Object?> _meeting({String? place}) => {
  ...entry('e-1', 'Event', label: 'Site meeting', atTime: '2026-05-12T14:30:00Z'),
  'day': '2026-05-12',
  'place': ?place,
};

/// The entries of the business as the app reads them from [door].
Future<ProjectBook> _read(FakeProjectDoor door) async {
  final repository = ProjectRepository(door.call);
  return (await repository.projects('ws')).withWork(await repository.dated('ws', _day, _day.add(const Duration(days: 1))));
}

/// The editor of [kind], open on that day; with [event], for the time it becomes.
ProjectEditorState _editor(ProjectBook book, ProjectKind kind, {ProjectEntry? event}) => ProjectEditorState(
  ProjectEditorRequest(
    workspaceId: 'ws',
    kind: kind,
    day: _day,
    scope: ProjectEditorScope(book: book, active: 'p-1'),
    event: event,
  ),
  null,
  decimals: 2,
);

void main() {
  final en = AppLocalizationsEn();
  final days = CalendarDays(_day, _day.add(const Duration(days: 1)), null);

  test('a typed place goes to the server without its blanks, an empty one not at all', () async {
    final door = FakeProjectDoor();
    final book = await _read(door);
    for (final (typed, sent) in [('  Cellar ', 'Cellar'), ('', null)]) {
      final editor = _editor(book, ProjectKind.event);
      editor.fields[ProjectField.label].text = 'Site meeting';
      editor.fields[ProjectField.minutes].text = '1:00';
      editor.fields[ProjectField.place].text = typed;
      await ProjectRepository(door.call).add('ws', editor.entryDraft(null), converting: false);
      final data = door.callsOf('add').last.$2;
      expect(data['place'], sent);
      expect(data.containsKey('place'), sent != null, reason: 'a server of before knows no such key');
    }
  });

  test('more than 120 characters are said at the field, by the app and by the server', () async {
    final editor = _editor(await _read(FakeProjectDoor()), ProjectKind.event);
    editor.fields[ProjectField.place].text = 'x' * 120;
    expect(editor.problems(en), isNot(contains(ProjectField.place)));
    editor.fields[ProjectField.place].text = 'x' * 121;
    expect(editor.problems(en)[ProjectField.place], en.projectsTooLong(120));
    expect(RefusedField.values.map((f) => f.wire), contains('place'));
  });

  test('it stands beside the project in the calendar of the business and of the member', () async {
    final book = await _read(FakeProjectDoor(entries: [_meeting(place: 'Cellar')]));
    expect(projectCalendarItems(book, days).single.body, 'Website · Cellar');
    expect(projectCalendarItems(await _read(FakeProjectDoor(entries: [_meeting()])), days).single.body, 'Website');
    final own = MemberTimeBook(
      projects: const [MemberProject(id: 'p-1', title: 'Website', starts: '2026-01-01')],
      times: const [],
      tasks: [MemberTask(id: 'e-1', project: 'p-1', day: '2026-05-12', minutes: 60, label: 'Site meeting', atTime: _day, place: 'Cellar')],
    );
    expect(memberCalendarItems(own, days).single.body, 'Website · Cellar');
  });

  test('the time made of the event says in its note where it was', () async {
    for (final (place, note) in [('Cellar', 'Site meeting, Cellar'), (null, 'Site meeting')]) {
      final book = await _read(FakeProjectDoor(entries: [_meeting(place: place)]));
      final event = book.entries.single;
      expect(event.place, place);
      final editor = _editor(book, ProjectKind.time, event: event);
      expect(editor.fields.text(ProjectField.label), note);
      expect(editor.entryDraft(null).place, isNull, reason: 'time has no place of its own');
    }
  });
}
