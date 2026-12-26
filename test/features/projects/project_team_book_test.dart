// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The book says who does what: read from a server that names the worker and from one of before, sent only when the person
// was asked, and an event given to somebody, done and opened again, each sent once more after a lost answer.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/features/projects/application/project_actions.dart';
import 'package:deskilo/features/projects/application/project_refusal.dart';
import 'package:deskilo/features/projects/data/project_command.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_draft.dart';
import 'package:deskilo/features/projects/domain/project_overview.dart';
import 'package:deskilo/features/projects/presentation/project_words.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// An event of the project, done by whom [doer] names.
ProjectEntryDraft _event(ProjectDoer? doer) => ProjectEntryDraft(
  id: 'e-1',
  kind: ProjectKind.event,
  project: 'p-1',
  label: 'Review',
  day: DateTime(2026, 12, 12),
  minutes: 60,
  doer: doer,
);

/// The book of [entries] as the app reads it.
Future<ProjectBook> _read(List<ProjectRow> entries) => openBook(ProjectRepository(FakeProjectDoor(entries: entries).call), ws);

/// The refusal of the server with [code] and [details].
Refusal _refusal(String code, String details) => Refusal(code: code, message: 'refused', details: details);

void main() {
  test('an entry sends who does it only when the person was asked, and nobody as null', () async {
    final door = FakeProjectDoor();
    final repository = ProjectRepository(door.call);
    for (final doer in <ProjectDoer?>[null, (member: null), (member: 'm-2')]) {
      await repository.add(ws, _event(doer).under('e-2'), converting: false);
    }
    final sent = [for (final (_, data) in door.callsOf('add')) data];
    expect([for (final data in sent) data.containsKey('worker')], [false, true, true]);
    expect([for (final data in sent) data['worker']], [null, null, 'm-2']);
    expect(sent.last['id'], 'e-2');
  });

  test('nobody is told from a server that does not say, and only the latter makes a book of before', () async {
    final named = {...entry('e-1', 'Event'), 'worker': 'm-2', 'done_on': '2026-12-13'};
    final nobody = {...entry('e-2', 'Event'), 'worker': null, 'done_on': null};
    final before = entry('e-3', 'Event');

    final knowing = await _read([named, nobody]);
    expect([for (final e in knowing.entries) e.worker], ['m-2', null]);
    expect([for (final e in knowing.entries) (e.done, e.doneOn)], [(true, '2026-12-13'), (false, null)]);
    expect(knowing.knowsTeam, isTrue);
    expect((await _read([named, before])).knowsTeam, isFalse);
    expect((await _read([before])).entries.single.doer, isNull);
    expect((await _read([])).knowsTeam, isTrue, reason: 'nothing says that it does not');
  });

  test('the dated work of one member is what they do, whoever recorded it', () async {
    final at = DateTime.utc(2026, 12, 12, 9).toIso8601String();
    final book = await _read([
      {...entry('t-1', 'Time', atTime: at), 'worker': 'm-1', 'created_by_user': 'u-2'},
      {...entry('t-2', 'Time', atTime: at), 'worker': 'm-2', 'created_by_user': 'u-1'},
    ]);
    final from = DateTime.utc(2026, 12, 12), to = DateTime.utc(2026, 12, 13);
    expect(book.timedBetween(from, to, worker: 'm-2').single.id, 't-2');
    expect(book.timedBetween(from, to, recordedBy: 'u-2').single.id, 't-1');
    expect(book.timedBetween(from, to), hasLength(2));
  });

  test('assign, done and reopen are sent once more after a lost answer and happen once', () async {
    final door = LossyDoor();
    final repository = ProjectRepository(door.call);
    final actions = ProjectActions(repository);
    Future<ProjectEntry> event() async => (await openBook(repository, ws)).entriesOf('p-1').single;
    await door.server(ws, 'create', project());
    await repository.add(ws, _event((member: 'm-1')), converting: false);

    door.lost.addAll({'assign': 1, 'done': 1, 'reopen': 1});
    await actions.assign(ws, await event(), 'm-2');
    expect((await event()).worker, 'm-2');
    expect([for (final (_, data) in door.callsOf('assign')) data], [
      for (var i = 0; i < 2; i++) {'id': 'e-1', 'project': 'p-1', 'worker': 'm-2', 'expected_worker': 'm-1'},
    ]);

    await actions.done(ws, await event());
    expect((await event()).done, isTrue);
    await actions.reopen(ws, await event());
    expect((await event()).done, isFalse);
    expect((door.callsOf('done').length, door.callsOf('reopen').length), (2, 2));

    await actions.assign(ws, await event(), null);
    final (_, last) = door.callsOf('assign').last;
    expect(last, {'id': 'e-1', 'project': 'p-1', 'worker': null, 'expected_worker': 'm-2'});
    expect((await event()).doer, (member: null));
  });

  test('an event that changed, one that is done and a person who left are told apart', () async {
    final door = LossyDoor();
    final repository = ProjectRepository(door.call);
    await door.server(ws, 'create', project());
    await repository.add(ws, _event((member: 'm-1')), converting: false);
    final seen = (await openBook(repository, ws)).entriesOf('p-1').single;
    await repository.assign(ws, seen, 'm-2');
    final changed = throwsA(predicate((Object e) => projectEventChanged(e) && !projectEventDone(e) && !projectChanged(e)));
    await expectLater(repository.assign(ws, seen, 'm-3'), changed);
    await repository.done(ws, seen);
    final done = throwsA(predicate((Object e) => projectEventDone(e) && !projectEventChanged(e)));
    await expectLater(repository.assign(ws, seen, 'm-3'), done);

    final gone = projectRefusalOf(_refusal(DkCode.dkg11, '{"field": "worker", "reason": "unknown"}'))!;
    expect((gone.field, gone.reason), (RefusedField.worker, 'unknown'));
    expect(projectEventDone(_refusal(DkCode.dkg11, '{"field": "id", "reason": "not_an_event"}')), isFalse);
  });

  test('the next event without an hour is said without one', () {
    const format = AppFormat(locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24, weekStart: WeekStartPref.monday);
    String said(DateTime? at) => projectNextText(
      en,
      format,
      null,
      ProjectNextEvent(id: 'e-1', label: 'Review', day: '2026-12-26', atTime: at, minutes: 60),
    );
    final whole = said(DateTime.utc(2026, 12, 26, 9));
    expect(whole, contains(', 09:00, '));
    expect(said(null), whole.replaceFirst(', 09:00', ''));
  });
}
