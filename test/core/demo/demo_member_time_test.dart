// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's members' time by the rules of the server: each refusal beside a call that is answered, what a decision does, and
// what the person who invoices is told meanwhile.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/demo/seed/demo_member_time_seed.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

typedef _Row = Map<String, Object?>;

/// The rows the door answered under [part].
List<_Row> _rows(Object? answer, String part) => ((answer! as _Row)[part]! as List).cast<_Row>();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DemoJourney journey;

  setUp(() => journey = DemoJourney.start(persona: DemoPersona.member));
  tearDown(() => journey.dispose());

  /// Asks the door as [persona]; the answer, or the code and the detail of the refusal.
  Future<Object?> got(String op, [_Row data = const {}, DemoPersona persona = DemoPersona.member]) async {
    journey.root.read(demoSessionControllerProvider.notifier).viewAs(persona);
    final container = ProviderContainer(overrides: demoOverrides(journey.fixture));
    try {
      container
        ..listen(myPermissionsProvider, (_, _) {})
        ..listen(enabledFeaturesSyncProvider, (_, _) {})
        ..listen(myMemberProvider, (_, _) {});
      await container.read(currentWorkspaceProvider.future);
      await container.read(myMemberProvider.future);
      await Future<void>.delayed(Duration.zero);
      return await container.read(projectCommandProvider)('ws-1', op, data);
    } on Object catch (e) {
      return '${serverErrorCode(e)} ${serverErrorDetails(e) ?? ''}'.trim();
    } finally {
      container.dispose();
    }
  }

  final day = demoOpenHouseEntries(demoSeedNow)[2]['day']! as String;
  _Row hours(String id, [_Row more = const {}]) => {
    'id': id,
    'project': demoOpenHouseId,
    'kind': 'Time',
    'label': 'Work',
    'day': day,
    'at_time': null,
    'minutes': 120,
    ...more,
  };
  Future<_Row> time(String id) async => _rows(await got('mine'), 'entries').firstWhere((e) => e['id'] == id);
  Future<void> decide({String? words}) async {
    final fixture = journey.fixture..becomePersona(DemoPersona.owner);
    final request = fixture.events.events.lastWhere((e) => e.type == EventType.projectTime && e.isPending);
    words == null
        ? await fixture.events.respond(request.id, accept: true)
        : await fixture.events.decline(request.id, words);
    fixture.becomePersona(DemoPersona.member);
  }

  test('added, declined, corrected and accepted; the owner is told of it only then', () async {
    Future<int> posted() async =>
        ((await got('overview', {'project': demoOpenHouseId}, DemoPersona.owner))! as _Row)['minutes_posted']! as int;
    Future<Iterable<Object?>> listed([_Row data = const {}]) async => _rows(
      await got('list', data, DemoPersona.owner),
      'entries',
    ).where((e) => e['id'] == 'n-1').map((e) => e['state']);
    final before = await posted();
    expect(await got('add', hours('n-1')), isEmpty);
    expect(await got('add', hours('n-1')), {'replayed': true});
    expect(await got('add', hours('n-1', {'minutes': 60})), startsWith(DkCode.dkg30));
    expect((await time('n-1'))['state'], 'awaiting');
    expect(await posted(), before);
    expect(await listed(), isEmpty);
    expect(await listed({'states': true}), ['awaiting']);
    await decide(words: 'Which work?');
    expect(await time('n-1'), containsPair('state', 'returned'));
    expect(await time('n-1'), containsPair('reason', 'Which work?'));
    expect(await got('submit', {'id': 'n-1', 'project': demoOpenHouseId, 'label': 'Chairs'}), isEmpty);
    await decide();
    expect(await time('n-1'), allOf(containsPair('state', 'posted'), containsPair('reason', null)));
    expect(await posted(), before + 120);
  });

  test('who may, with the member as control', () async {
    expect(await got('mine', const {}, DemoPersona.kiosk), 'DKN01 {"reason":"right"}');
    expect(await got('add', hours('n-2', {'project': 'another'})), 'DKN01 {"reason":"team"}');
    expect(await got('add', hours('n-2')), isEmpty);
    final mine = await got('mine');
    expect(_rows(mine, 'projects').single.keys.toSet(), {'id', 'title', 'starts', 'ends', 'closed_on', 'rated'});
    expect(_rows(mine, 'entries').first.keys.toSet(), {
      'id',
      'project',
      'day',
      'at_time',
      'minutes',
      'label',
      'state',
      'reason',
    });
    expect(_rows(mine, 'events').single.keys.toSet(), {
      'id',
      'project',
      'day',
      'at_time',
      'minutes',
      'label',
      'place',
      'done_on',
    });
  });

  test('what is sent', () async {
    for (final (more, wants) in <(_Row, String)>[
      ({'minutes': 0}, '"field":"minutes","reason":"not_positive"'),
      ({'minutes': 1441}, '"field":"minutes","reason":"too_large"'),
      ({'day': '2999-01-01'}, '"field":"day","reason":"in_future"'),
      ({'day': '2000-01-01'}, '"field":"day","reason":"outside_project"'),
      ({'label': ' '}, '"field":"label","reason":"missing"'),
      ({'kind': 'Sale'}, '"field":"kind","reason":"unexpected"'),
      ({'id': null}, '"field":"id","reason":"missing"'),
    ]) {
      expect(await got('add', hours('n-3', more)), contains(wants));
    }
    expect(await got('add', hours('n-3', {'minutes': 1440, 'sell': '500', 'worker': 'member-1'})), isEmpty);
    expect(journey.fixture.events.events.last.payload.toString(), isNot(contains('500')));
    expect(journey.fixture.events.events.last.actorMemberId, DemoPersona.member.memberId);
  });

  test('taken back, and out; what was accepted stays', () async {
    _Row of(String id) => {'id': id, 'project': demoOpenHouseId};
    expect(await got('remove', of('open-house-signs')), contains('"reason":"not_ready","state":"awaiting"'));
    expect(await got('withdraw', of('open-house-signs')), isEmpty);
    expect(await got('withdraw', of('open-house-signs')), {'replayed': true});
    expect(await got('remove', of('open-house-signs')), isEmpty);
    expect(await got('remove', of('open-house-signs')), {'replayed': true});
    for (final op in ['withdraw', 'remove', 'submit']) {
      expect(await got(op, {...of('open-house-plan'), 'label': 'Other'}), contains('"reason":"posted"'), reason: op);
    }
  });

  test('the owner sets a rate, and only then the member it is for could record time', () async {
    _Row rate(String id, [_Row more = const {'sell': '50.5'}]) => {
      'id': 'open-house-$id',
      'project': demoOpenHouseId,
      ...more,
    };
    const owner = DemoPersona.owner;
    expect(await got('rate', rate('chiara'), owner), isEmpty);
    expect(await got('rate', rate('chiara'), owner), {'replayed': true});
    expect(await got('rate', rate('chiara', {'sell': '0'}), owner), contains('"field":"sell","reason":"not_positive"'));
    expect(await got('rate', rate('chiara', {'sell': '1.005'}), owner), contains('"reason":"precision"'));
    expect(await got('rate', rate('chiara', const {}), owner), contains('"field":"sell","reason":"missing"'));
    expect(await got('rate', rate('tour'), owner), contains('"reason":"not_a_member"'));
    expect(await got('rate', rate('bruno', {'sell': null}), owner), isEmpty);
    expect((await time('open-house-signs'))['state'], 'awaiting', reason: 'what was recorded stays as it is');

    // without a rate the time is taken in, not billable; of the rate the member reads only whether there is one
    Future<Object?> rated() async =>
        _rows(await got('mine'), 'projects').firstWhere((p) => p['id'] == demoOpenHouseId)['rated'];
    expect(await rated(), isFalse);
    expect(await got('add', hours('n-4')), isEmpty);
    expect(await got('rate', rate('bruno'), owner), isEmpty);
    expect(await rated(), isTrue);
    final kept = _rows(await got('list', const {'states': true}, owner), 'entries').firstWhere((e) => e['id'] == 'n-4');
    expect(kept['sell'], isNull, reason: 'a rate set later changes nothing that stands');
  });

  test('time on a project that is not billable needs no price, and gets one when it becomes billable', () async {
    const owner = DemoPersona.owner;
    final day = _rows(await got('list', const {}, owner), 'projects').firstWhere((p) => p['id'] == demoOpenHouseId)['starts'];
    _Row own([_Row more = const {}]) => {'id': 'own-1', 'project': demoOpenHouseId, ...more};
    _Row work(_Row more) => own({'kind': 'Time', 'label': 'Accounts', 'day': day, 'minutes': 60, 'billable': false, ...more});
    Future<_Row> stands() async =>
        _rows(await got('list', const {'states': true}, owner), 'entries').firstWhere((e) => e['id'] == 'own-1');

    expect(await got('add', work(const {'sell': '80'}), owner), contains('"field":"sell","reason":"unexpected"'));
    expect(await got('add', work(const {'kind': 'Sale'}), owner), contains('"field":"billable","reason":"unexpected"'));
    expect(await got('add', work(const {'billable': true}), owner), contains('"field":"sell","reason":"missing"'));
    expect(await got('add', work(const {}), owner), isEmpty);
    expect(await got('add', work(const {}), owner), {'replayed': true});
    expect(((await stands())['state'], (await stands())['sell']), ('not_billable', null));

    Future<Object?> bill(_Row more) => got('set_billable', own({'billable': true, ...more}), owner);
    expect(await bill(const {}), contains('"field":"sell","reason":"missing"'));
    expect(await bill(const {'sell': '0'}), contains('"field":"sell","reason":"not_positive"'));
    expect(await bill(const {'sell': '1.005'}), contains('"reason":"precision"'));
    expect((await stands())['state'], 'not_billable', reason: 'a refusal changes nothing');
    expect(await bill(const {'sell': '50.5'}), isEmpty);
    expect(await bill(const {'sell': '50.50'}), {'replayed': true});
    expect(await bill(const {'sell': '60'}), contains('"field":"sell","reason":"unexpected"'));
    expect(((await stands())['state'], (await stands())['sell']), ('ready', 50.5));
  });
}
