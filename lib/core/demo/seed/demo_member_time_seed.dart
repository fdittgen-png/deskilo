// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's project with a team: the open house of the Studio. Ada looks after it, Bruno recorded three times on it, one
// accepted, one waiting and one declined with the reason, and Chiara has no rate yet.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../data/demo_member_time.dart';
import '../data/demo_project_place.dart' show demoNoPlace;
import '../data/event_repository.dart';
import '../demo_clock.dart';
import '../demo_persona.dart';

/// The open house, by its id.
const demoOpenHouseId = 'studio-project-open-house';

/// The project of the open house, over the day [now] falls on.
Map<String, Object?> demoOpenHouse(DateTime now) => {
  'id': demoOpenHouseId,
  'title': 'Open house',
  'category': 'Consulting',
  'category_id': null,
  'customer': 'demo-customer-lumi',
  'starts': _day(now, -21),
  'ends': _day(now, 30),
  'hours': 40,
  'budget': 3000,
  'lead': DemoPersona.owner.memberId,
  'supply': null,
  'vat_rate_id': null,
  'cost_budget': null,
  'closed_on': null,
  ...demoNoPlace,
  'revision': 1,
};

/// The milestones of the open house: the first is achieved and its price is ready to invoice, the workshops come next, and
/// the customer accepts the last one.
List<Map<String, Object?>> demoOpenHouseMilestones(DateTime now) {
  Map<String, Object?> row(String id, String title, int weight, int due) => {
    'id': 'open-house-$id',
    'project': demoOpenHouseId,
    'title': title,
    'due': _day(now, due),
    'weight': weight,
    'needs_acceptance': false,
    'revision': 1,
  };
  return [
    {
      ...row('milestone-plan', 'Rooms planned', 20, -3),
      'achieved_on': _day(now, -3),
      'was_achieved': true,
      'revision': 2,
    },
    {...row('milestone-workshop', 'First workshop', 30, 3), 'amount': 2160},
    {...row('milestone-day', 'The day itself', 50, 28), 'needs_acceptance': true},
  ];
}

/// The team, the events and the time of the open house.
List<Map<String, Object?>> demoOpenHouseEntries(DateTime now) {
  final owner = DemoPersona.owner.memberId, bruno = DemoPersona.member.memberId, chiara = DemoPersona.admin.memberId;
  Map<String, Object?> row(String id, String kind, String label, int offset, int minutes, String worker) => {
    'id': 'open-house-$id',
    'project': demoOpenHouseId,
    'kind': kind,
    'label': label,
    'day': _day(now, offset),
    'minutes': minutes,
    'worker': worker,
  };
  return [
    {...row('tour', 'Event', 'Tour of the rooms', 2, 60, bruno), 'at_time': _at(now, 2, 15)},
    {
      ...row('signs', 'Time', 'Signs for the entrance', -1, 90, bruno),
      'sell': 45,
      'at_time': _at(now, -1, 14),
      'review': demoTimeAwaiting,
      'event': _waiting,
    },
    {...row('calls', 'Time', 'Phone calls', -2, 60, bruno), 'sell': 45, 'review': demoTimeReturned, 'event': _declined},
    {...row('plan', 'Time', 'Plan of the rooms', -3, 120, bruno), 'sell': 45, 'event': _accepted},
    {...row('owner', 'Partner', 'Host', -21, 60, owner), 'sell': 80},
    {...row('bruno', 'Partner', 'Helper', -21, 60, bruno), 'sell': 45},
    row('chiara', 'Partner', 'Reception', -21, 60, chiara),
  ];
}

const _waiting = 'demo-time-waiting', _declined = 'demo-time-declined', _accepted = 'demo-time-accepted';

/// Files the requests of Bruno's three times among the [events]; the owner decided two of them the hour after.
void seedDemoMemberTime(FakeEventRepository events, DateTime now) {
  final project = demoOpenHouse(now), entries = demoOpenHouseEntries(now), owner = DemoPersona.owner.memberId;

  /// Files the request [id] about the time of the day [offset], as the member did that evening.
  void file(String id, int offset) => events.fileProjectTime(
    'ws-1',
    project,
    entries.firstWhere((e) => e.containsValue(id)),
    id: id,
    filed: _moment(now, offset, 17),
  );
  file(_accepted, -3);
  events.seedDecision(owner, decided: _moment(now, -3, 18));
  file(_declined, -2);
  events.seedDecision(owner, decided: _moment(now, -2, 18), reason: 'Please say whom you called.');
  file(_waiting, -1);
}

/// The day [offset] days after [now], `yyyy-mm-dd`.
String _day(DateTime now, int offset) {
  final today = demoDateOf(now);
  return isoDay(DateTime(today.year, today.month, today.day + offset));
}

/// [hour] o'clock on the day [offset] days after [now].
DateTime _moment(DateTime now, int offset, int hour) {
  final today = demoDateOf(now);
  return demoAt(today.year, today.month, today.day + offset, hour);
}

/// The same moment as the server writes it.
String _at(DateTime now, int offset, int hour) => _moment(now, offset, hour).toIso8601String();
