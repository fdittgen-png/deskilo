// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A member's own time on the Demo's projects, by the rules of the server's `project_member_time`: who may, what is refused and
// what a decision does to the time it is about.
import 'dart:convert';

import '../../codes/dk_code.dart';
import '../../failure/app_failure.dart';
import '../routing/demo_viewer.dart';
import 'demo_project_bookings.dart';
import 'demo_project_invoice.dart' show DemoProjectRequests, DemoProjectRow;
import 'demo_project_team.dart';
import 'event_repository.dart';

/// How far a member's time is, under the name the server keeps it by; posted time has none.
const demoTimeAwaiting = 'awaiting', demoTimeReturned = 'returned';

/// The longest time one entry of a member holds, in minutes, and its longest words.
const _mostMinutes = 1440, _mostWords = 180;

/// The answer to a request that was carried out before.
const DemoProjectRow _replayed = {'replayed': true};

/// Whether [op] with [data] is a member's own for who looks through [viewer]: always what only a member does, time without a word
/// of its price, and adding and taking out for a person who may not invoice.
bool demoAsksAsMember(String op, DemoProjectRow data, DemoViewer? viewer) =>
    viewer != null &&
        op == 'add' &&
        data['kind'] == 'Time' &&
        viewer.recordsTime &&
        viewer.timeIsOn &&
        !const ['sell', 'billable', 'worker', 'supplier', 'milestone'].any(data.containsKey) ||
    const {'mine', 'submit', 'withdraw'}.contains(op) ||
    const {'add', 'remove'}.contains(op) && viewer != null && !viewer.invoices;

/// Refuses the person for [reason], as the server words it.
Refusal _notAllowed(String reason) =>
    Refusal(code: DkCode.dkn01, message: 'not allowed to record time', details: jsonEncode({'reason': reason}));

/// The projects, the entries and the requests of one business, as a member's request finds them, with its day [today] and
/// the day a moment falls on by its clock.
class DemoMemberTime {
  const DemoMemberTime({
    required this.workspaceId,
    required this.projects,
    required this.entries,
    required this.asked,
    required this.events,
    required this.team,
    required this.dayOf,
    required this.bookings,
  });

  final String workspaceId;
  final List<DemoProjectRow> projects, entries;
  final DemoProjectRequests asked;

  /// The requests of the business; null where nobody decides, and time is posted at once.
  final FakeEventRepository? events;
  final DemoProjectTeam team;
  final String Function(DateTime at) dayOf;

  /// The bookings of the business an event may be made of.
  final DemoProjectBookings bookings;

  /// Carries out [op] with [data] for who looks through [viewer].
  Future<DemoProjectRow> run(String op, DemoProjectRow data, DemoViewer? viewer) async {
    final me = team.me;
    if (viewer == null || me == null || !viewer.recordsTime) {
      throw _notAllowed('right');
    }
    if (!viewer.timeIsOn) {
      throw _notAllowed('feature');
    }
    if (op == 'mine') return _mine(me);
    final id = data['id'] as String?;
    if (id == null) throw demoProjectRefused('id', 'missing');
    final e = entries
        .where((e) => e['id'] == id && e['project'] == data['project'] && e['kind'] == 'Time' && e['worker'] == me)
        .firstOrNull;
    final project = _teamsOf(me).where((p) => p['id'] == data['project']).firstOrNull;
    // what is theirs stays theirs to take back or out after they left the team
    if (project == null && (e == null || op == 'add' || op == 'submit')) throw _notAllowed('team');
    final reviewed = events != null && (viewer.settings?.read<bool>(_reviewKey) ?? true);
    if (op == 'add' && data['kind'] == 'Event' && data['reservation'] != null) return _addBooked(project!, me, data);
    if (op == 'add') return _add(project!, me, data, reviewed: reviewed);
    if (e == null) return _removeBooked(me, op, id, data['project']);
    return switch (op) {
      'submit' => _submit(project!, e, data, reviewed: reviewed),
      'withdraw' => await _withdraw(e),
      _ => _remove(e),
    };
  }

  /// Takes the event [id] out of [project] when [me] made it of their own booking, which stays; one that is gone already is
  /// answered as before, and everything else is not theirs to change.
  DemoProjectRow _removeBooked(String me, String op, String id, Object? project) {
    if (op != 'remove') throw demoProjectRefused('id', 'unknown');
    final e = entries.where((e) => e['id'] == id).firstOrNull;
    if (e == null) return _replayed;
    final own = e['project'] == project && e['kind'] == 'Event' && e['worker'] == me && e['made_by'] == me;
    if (!own || e['reservation'] == null) throw demoProjectRefused('id', 'unknown');
    entries.remove(e);
    return {};
  }

  /// The projects whose team names [me].
  Iterable<DemoProjectRow> _teamsOf(String me) => projects.where((p) => _places(p, me).isNotEmpty);

  /// The places of [me] on the team of [project].
  Iterable<DemoProjectRow> _places(DemoProjectRow project, String me) =>
      entries.where((e) => e['project'] == project['id'] && e['kind'] == 'Partner' && e['worker'] == me);

  /// What [me] reads: the projects of their teams, their time and their events, and no key more than the server answers.
  DemoProjectRow _mine(String me) {
    final teams = _teamsOf(me).toList();
    DemoProjectRow only(DemoProjectRow row, List<String> keys) => {for (final key in keys) key: row[key]};
    const span = ['id', 'project', 'day', 'at_time', 'minutes', 'label'];
    return {
      'projects': [
        for (final p in teams)
          {
            ...only(p, const ['id', 'title', 'starts', 'ends', 'closed_on']),
            // whether there is a rate, never which
            'rated': _rateOf(p, me) != null,
          },
      ],
      'entries': [
        for (final e in entries)
          if (e['kind'] == 'Time' && e['worker'] == me)
            {
              ...only(e, span),
              'state': e['review'] ?? 'posted',
              'reason': e['review'] == demoTimeReturned ? events?.declineReasonOf('${e['event']}') : null,
            },
      ],
      'events': [
        for (final e in entries)
          if (e['kind'] == 'Event' && e['worker'] == me && teams.any((p) => p['id'] == e['project']))
            {
              ...only(e, const [...span, 'place', 'done_on']),
              if (e['reservation'] != null) ...{'removable': e['made_by'] == me, ...bookings.shownOn(e)},
            },
      ],
    };
  }

  /// Files the booking [data] names, which [me] made for themselves, as an event of [project].
  DemoProjectRow _addBooked(DemoProjectRow project, String me, DemoProjectRow data) {
    final key = 'add:${data['id']}', content = jsonEncode(data);
    if (asked[key]?.content == content) return _replayed;
    final booked = bookings.timesOf(data);
    if (booked['member'] != me) throw demoBookingNotAllowed('booking');
    if (demoBookedOn(entries, data)) return _replayed;
    if (project['closed_on'] != null) throw demoProjectRefused('project', 'closed');
    final day = booked['day']! as String;
    if (day.compareTo(project['starts']! as String) < 0 ||
        project['ends'] != null && day.compareTo(project['ends']! as String) > 0) {
      throw demoProjectRefused('day', 'outside_project');
    }
    entries.insert(0, {
      'id': data['id'],
      'project': project['id'],
      'kind': 'Event',
      'label': data['label'],
      'worker': me,
      'made_by': me,
      ...booked..remove('member'),
    });
    asked[key] = (content: content, draft: null, bills: const []);
    return {};
  }

  /// What an hour of [me] on [project] is invoiced at; null where their place on the team has no rate.
  Object? _rateOf(DemoProjectRow project, String me) => _places(project, me).map((e) => e['sell']).nonNulls.firstOrNull;

  /// Files new time of [me] on [project] at the rate of their place on the team; without one it is not billable.
  DemoProjectRow _add(DemoProjectRow project, String me, DemoProjectRow data, {required bool reviewed}) {
    if (data['kind'] != 'Time') throw demoProjectRefused('kind', 'unexpected');
    final key = 'add:${data['id']}', content = jsonEncode(data);
    if (asked[key]?.content == content) return _replayed;
    if (asked.containsKey(key) || entries.any((e) => e['id'] == data['id'])) {
      throw const Refusal(code: DkCode.dkg30, message: 'this id already holds another record');
    }
    final rate = _rateOf(project, me);
    final e = <String, Object?>{
      'id': data['id'],
      'project': project['id'],
      'kind': 'Time',
      'worker': me,
      'sell': rate,
      if (rate == null) 'billable': false,
    };
    _say(project, e, data, reviewed: reviewed);
    entries.insert(0, e);
    asked[key] = (content: content, draft: null, bills: const []);
    return {};
  }

  /// Sends [e], which came back, again with what [data] changes of it.
  DemoProjectRow _submit(DemoProjectRow project, DemoProjectRow e, DemoProjectRow data, {required bool reviewed}) {
    final same = _spoken.every((key) => !data.containsKey(key) || data[key] == e[key]);
    if (e['review'] != demoTimeReturned && same) return _replayed;
    _checkReturned(e);
    _say(project, e, data, reviewed: reviewed);
    return {};
  }

  /// Takes [e] back before it is decided.
  Future<DemoProjectRow> _withdraw(DemoProjectRow e) async {
    if (e['review'] == null) throw demoProjectRefused('id', 'posted');
    if (e['review'] == demoTimeReturned) return _replayed;
    final event = e['event']! as String;
    await events?.withdraw(workspaceId, event, requestId: 'withdraw:$event');
    e['review'] = demoTimeReturned;
    return {};
  }

  /// Takes [e], which came back, out for good.
  DemoProjectRow _remove(DemoProjectRow e) {
    _checkReturned(e);
    entries.remove(e);
    return {};
  }

  /// Refuses a change of [e] unless it came back.
  void _checkReturned(DemoProjectRow e) {
    if (e['review'] == null) throw demoProjectRefused('id', 'posted');
    if (e['review'] == demoTimeAwaiting) {
      throw demoProjectRefused('id', 'not_ready', more: {'state': demoTimeAwaiting});
    }
  }

  /// What a member says of their time.
  static const _spoken = ['label', 'day', 'at_time', 'minutes'];

  /// Writes what [data] says into [e] once nothing of it is refused, and asks for its decision when it is [reviewed].
  void _say(DemoProjectRow project, DemoProjectRow e, DemoProjectRow data, {required bool reviewed}) {
    final next = {
      ...e,
      for (final key in _spoken)
        if (data.containsKey(key)) key: data[key],
    };
    if (project['closed_on'] != null) throw demoProjectRefused('project', 'closed');
    _check(project, next);
    e
      ..addAll(next)
      ..['review'] = reviewed ? demoTimeAwaiting : null
      ..['event'] = reviewed ? events!.fileProjectTime(workspaceId, project, next) : null;
  }

  /// Refuses what the time [e] may not say on [project].
  void _check(DemoProjectRow project, DemoProjectRow e) {
    final words = (e['label'] as String? ?? '').trim(), day = e['day'] as String?, minutes = e['minutes'] as int?;
    if (words.isEmpty) throw demoProjectRefused('label', 'missing');
    if (words.length > _mostWords) throw demoProjectRefused('label', 'too_long');
    if (day == null) throw demoProjectRefused('day', 'missing');
    if (minutes == null) throw demoProjectRefused('minutes', 'missing');
    if (minutes <= 0) throw demoProjectRefused('minutes', 'not_positive');
    if (minutes > _mostMinutes) throw demoProjectRefused('minutes', 'too_large');
    if (day.compareTo(team.today) > 0) throw demoProjectRefused('day', 'in_future');
    final at = DateTime.tryParse(e['at_time'] as String? ?? '');
    final ends = project['ends'] as String?;
    // work that ends at midnight belongs to the day before
    final last = at == null ? day : dayOf(at.add(Duration(minutes: minutes - 1)));
    if (day.compareTo(project['starts']! as String) < 0 ||
        at != null && dayOf(at) != day ||
        ends != null && (day.compareTo(ends) > 0 || last.compareTo(ends) > 0)) {
      throw demoProjectRefused('day', 'outside_project');
    }
  }
}

/// The setting that says whether a member's time waits for a yes.
const _reviewKey = 'project.member_time_review';

/// Lets the time in [entries] follow the decisions of [events], as the server's trigger does: a yes posts it, every other end
/// gives it back. Only the time that still waits for that very request follows.
void followDemoTimeDecisions(FakeEventRepository events, List<DemoProjectRow> Function() entries) =>
    events.followProjectTime((id, {required accepted}) {
      for (final row in entries()) {
        if (row['event'] != id || row['review'] != demoTimeAwaiting) continue;
        row['review'] = accepted ? null : demoTimeReturned;
      }
    });
