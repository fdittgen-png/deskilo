// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's projects door says who does what as the server does: whose a new entry is, who may be named on it, the time
// an event becomes, and an event given to somebody, done and opened again.
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/features/projects/application/project_refusal.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart' show PinnedDayBoundaries;

/// A visit to the Demo with one project, the person looking ([me]) and a colleague ([other]).
class _Visit {
  final fixture = DemoFixture.build();
  late final ProjectCommand door;
  late final String w, me, other, today;

  /// Opens the Demo and files the project.
  Future<void> open() async {
    final container = ProviderContainer(
      overrides: [
        ...demoOverrides(fixture),
        dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
        myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
      ],
    )..listen(myMemberProvider, (_, _) {});
    addTearDown(container.dispose);
    w = (await container.read(currentWorkspaceProvider.future))!.id;
    me = (await container.read(myMemberProvider.future))!.id;
    final people = fixture.workspaces.otherMembers;
    other = people.firstWhere((m) => m.id != me && m.status == MemberStatus.active && !m.isKiosk).id;
    today = isoDay(demoWallClockOr(demoSeedNow, fixture.workspaces.target(w)!.timezone));
    door = container.read(projectCommandProvider);
    await door(w, 'create', {
      'id': 'p-1', 'title': 'Website', 'category': null, 'category_id': null, 'customer': me, //
      'starts': '2020-01-01', 'ends': null, 'hours': null, 'budget': null,
    });
  }

  /// The colleague leaves the business.
  void leave() => fixture.workspaces.otherMembers.removeWhere((m) => m.id == other);

  /// Files the entry [id] of [kind] with [more], by [op].
  Future<ProjectRow> file(String id, String kind, [ProjectRow more = const {}, String op = 'add']) => door(w, op, {
    'id': id, 'project': 'p-1', 'kind': kind, 'label': 'Review', 'day': today, 'at_time': null, 'minutes': 60, //
    'supplier': null, 'sell': '80', 'cost_net': null, ...more,
  });

  /// Asks [op] of the entry [id].
  Future<ProjectRow> ask(String op, String id, [ProjectRow more = const {}]) =>
      door(w, op, {'project': 'p-1', 'id': id, ...more});

  /// The entry [id] as the list answers it.
  Future<ProjectRow> held(String id) async =>
      ((await door(w, 'list', {}))['entries']! as List<ProjectRow>).firstWhere((e) => e['id'] == id);
}

/// What [send] was refused for: the field and the reason, or that the event changed.
Future<String?> _refused(Future<Object?> Function() send) async {
  try {
    await send();
  } on Object catch (e) {
    if (projectEventChanged(e)) return 'event_changed';
    final refusal = projectRefusalOf(e);
    return refusal == null ? '${serverErrorCode(e)}' : '${refusal.field.wire}/${refusal.reason}';
  }
  return null;
}

void main() {
  late _Visit visit;
  setUp(() async => (visit = _Visit()).open());

  test('time and an event are the person\'s who files them; a supplier\'s time and an event for nobody name none', () async {
    await visit.file('t-1', 'Time');
    await visit.file('e-1', 'Event');
    await visit.file('e-2', 'Event', {'worker': null});
    await visit.file('t-2', 'Time', {'supplier': 's-1', 'cost_net': '40'});
    await visit.file('t-3', 'Time', {'worker': visit.other});
    await visit.file('s-1', 'Sale');
    await visit.file('m-1', 'Partner', {'worker': visit.other});
    final workers = {for (final id in ['t-1', 'e-1', 'e-2', 't-2', 't-3', 's-1', 'm-1']) id: await visit.held(id)};
    expect(workers.map((id, e) => MapEntry(id, e['worker'])), {
      't-1': visit.me, 'e-1': visit.me, 'e-2': null, 't-2': null, 't-3': visit.other, 's-1': null, 'm-1': visit.other, //
    });
    expect(workers.values.every((e) => e.containsKey('worker') && e.containsKey('done_on')), isTrue);
  });

  test('who does not belong on an entry is refused by the name of the field, and nothing is filed', () async {
    visit.fixture.workspaces.otherMembers.add(
      Member(
        id: 'tablet', workspaceId: visit.w, userId: 'tablet', isAdmin: false, isOwner: false, //
        status: MemberStatus.active, isKiosk: true,
      ),
    );
    for (final (kind, more, refusal) in <(String, ProjectRow, String)>[
      ('Time', {'worker': null}, 'worker/missing'),
      ('Time', {'worker': 'nobody-here'}, 'worker/unknown'),
      ('Event', {'worker': 'tablet'}, 'worker/unknown'),
      ('Time', {'worker': visit.other, 'supplier': 's-1', 'cost_net': '40'}, 'worker/not_both'),
      ('Partner', {'worker': visit.other, 'supplier': 's-1'}, 'worker/not_both'),
      ('Sale', {'worker': visit.other}, 'worker/unexpected'),
      ('Purchase', {'worker': visit.other, 'supplier': 's-1', 'cost_net': '40'}, 'worker/unexpected'),
      ('Partner', {}, 'supplier/missing'),
    ]) {
      expect(await _refused(() => visit.file('x-1', kind, more)), refusal, reason: '$kind $more');
    }
    final entries = (await visit.door(visit.w, 'list', {}))['entries']! as List<ProjectRow>;
    expect(entries.where((e) => e['id'] == 'x-1'), isEmpty);
  });

  test('the time an event becomes is whose the event was, also of somebody who left, unless another is named', () async {
    for (final id in ['e-1', 'e-2', 'e-3', 'e-4']) {
      await visit.file(id, 'Event', {'worker': id == 'e-3' ? null : visit.other});
    }
    visit.leave();
    expect(await _refused(() => visit.file('e-1', 'Time', {'worker': null}, 'convert')), 'worker/missing');
    expect((await visit.held('e-1'))['kind'], 'Event', reason: 'refused, the event stands');
    await visit.file('e-1', 'Time', {}, 'convert');
    await visit.file('e-2', 'Time', {'worker': visit.other}, 'convert');
    await visit.file('e-3', 'Time', {}, 'convert');
    await visit.file('e-4', 'Time', {'supplier': 's-1', 'cost_net': '40'}, 'convert');
    expect(
      [for (final id in ['e-1', 'e-2', 'e-3', 'e-4']) (await visit.held(id))['worker']],
      [visit.other, visit.other, visit.me, null],
    );
    expect(await _refused(() => visit.file('t-9', 'Time', {'worker': visit.other})), 'worker/unknown');
    expect(await _refused(() => visit.file('e-1', 'Time', {'label': 'Again'}, 'convert')), 'event_changed');
  });

  test('an event is given to somebody on the state the person saw', () async {
    await visit.file('e-1', 'Event');
    await visit.file('t-1', 'Time');
    final toOther = {'worker': visit.other, 'expected_worker': visit.me};
    expect(await visit.ask('assign', 'e-1', toOther), isEmpty);
    expect((await visit.held('e-1'))['worker'], visit.other);
    expect(await visit.ask('assign', 'e-1', toOther), {'replayed': true});
    final toNobody = {'worker': null, 'expected_worker': visit.me};
    expect(await _refused(() => visit.ask('assign', 'e-1', toNobody)), 'event_changed');
    expect(await visit.ask('assign', 'e-1', {...toNobody, 'expected_worker': visit.other}), isEmpty);
    expect(await _refused(() => visit.ask('assign', 'e-1', {'worker': 'gone', 'expected_worker': null})), 'worker/unknown');
    expect(await _refused(() => visit.ask('assign', 'e-1')), 'worker/missing');
    expect(await _refused(() => visit.ask('assign', 't-1', toNobody)), 'id/not_an_event');
    expect(await _refused(() => visit.ask('done', 'e-9')), 'P0002');
  });

  test('an event is done today and opened again; while it is done it is given to nobody else', () async {
    await visit.file('e-1', 'Event');
    expect(await visit.ask('done', 'e-1'), isEmpty);
    expect((await visit.held('e-1'))['done_on'], visit.today);
    expect(await visit.ask('done', 'e-1'), {'replayed': true});
    final toOther = {'worker': visit.other, 'expected_worker': visit.me};
    expect(await _refused(() => visit.ask('assign', 'e-1', toOther)), 'id/done');
    expect(await visit.ask('assign', 'e-1', {'worker': visit.me, 'expected_worker': null}), {'replayed': true});
    expect(await visit.ask('reopen', 'e-1'), isEmpty);
    expect((await visit.held('e-1'))['done_on'], isNull);
    expect(await visit.ask('reopen', 'e-1'), {'replayed': true});
    expect(await visit.ask('assign', 'e-1', toOther), isEmpty);
  });

  test('the freelancer\'s time and event are their own', () async {
    final entries = (await visit.door(demoFreelancerSpaceId, 'list', {}))['entries']! as List<ProjectRow>;
    for (final e in entries) {
      expect(e['worker'], const {'Time', 'Event'}.contains(e['kind']) ? 'member-2' : isNull, reason: '${e['id']}');
    }
  });
}
