// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A member's own time over the projects' door. Nothing asked or answered here names a price, a customer or another person.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/data/enum_wire.dart';
import '../../../core/data/retry.dart';
import '../domain/member_time.dart';
import 'project_booking_row.dart';
import 'project_command.dart';

const _context = 'project_work_v1.mine';

/// Reads and files the time of the person who asks.
class MemberTimeRepository {
  const MemberTimeRepository(this._run);

  final ProjectCommand _run;

  /// Sends the write [op], and once more at once when the connection dropped before an answer came: the server answers what
  /// it did already without doing it again.
  Future<void> _send(String workspace, String op, ProjectRow data) => retryTransient(
    'member time $op',
    () => _run(workspace, op, data),
    delays: const [Duration(milliseconds: 1)],
  );

  /// The projects whose team names the person, their time and their events.
  Future<MemberTimeBook> mine(String workspace) async {
    final r = JsonReader.of(await _run(workspace, 'mine', {}), context: _context);
    return MemberTimeBook(
      projects: r.objects('projects', _project),
      times: r.objects('entries', _time),
      tasks: r.objects('events', _task),
    );
  }

  /// Files [draft] as new time.
  Future<void> add(String workspace, MemberTimeDraft draft) =>
      _send(workspace, 'add', {'kind': 'Time', ..._row(draft)});

  /// Sends time that came back again, as [draft] says it now.
  Future<void> submit(String workspace, MemberTimeDraft draft) => _send(workspace, 'submit', _row(draft));

  /// Takes the time [id] of [project] back before it is decided.
  Future<void> withdraw(String workspace, {required String id, required String project}) =>
      _send(workspace, 'withdraw', {'id': id, 'project': project});

  /// Takes the time [id] of [project], which came back, out for good.
  Future<void> remove(String workspace, {required String id, required String project}) =>
      _send(workspace, 'remove', {'id': id, 'project': project});

  static ProjectRow _row(MemberTimeDraft d) => {
    'id': d.id,
    'project': d.project,
    'day': d.day,
    'at_time': d.atTime?.toUtc().toIso8601String(),
    'minutes': d.minutes,
    'label': d.label,
  };

  static MemberProject _project(JsonReader r) => MemberProject(
    id: r.string('id'),
    title: r.string('title'),
    starts: r.string('starts'),
    ends: r.stringOrNull('ends'),
    closedOn: r.stringOrNull('closed_on'),
    // a server of before says nothing of it
    rated: r.raw('rated') != false,
  );

  static MemberTime _time(JsonReader r) => MemberTime(
    id: r.string('id'),
    project: r.string('project'),
    day: r.string('day'),
    atTime: r.dateTimeOrNull('at_time'),
    minutes: r.intOrNull('minutes') ?? 0,
    label: r.stringOr('label'),
    state: enumOr(MemberTimeState.values, r.string('state'), MemberTimeState.unknown, area: 'projects'),
    reason: r.stringOrNull('reason'),
  );

  static MemberTask _task(JsonReader r) => MemberTask(
    id: r.string('id'),
    project: r.string('project'),
    day: r.string('day'),
    atTime: r.dateTimeOrNull('at_time'),
    minutes: r.intOrNull('minutes') ?? 0,
    label: r.stringOr('label'),
    doneOn: r.stringOrNull('done_on'),
    booking: projectBookingOf(r),
    removable: r.raw('removable') == true,
    place: r.stringOrNull('place'),
  );
}
