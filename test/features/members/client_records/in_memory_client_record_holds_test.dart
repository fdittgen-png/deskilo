// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The holds and the policies kept in memory follow the server's functions: the right asked at every call, the refusals with
// their details, one answer for each request id, pages of fifty by a key that tells equal times apart, and the policies a
// record can be put under on the business's own day.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/members/data/in_memory_client_record_disposal.dart';
import 'package:deskilo/features/members/data/in_memory_client_record_holds.dart';
import 'package:deskilo/features/members/data/supabase_client_record_holds.dart';
import 'package:deskilo/features/members/domain/client_record.dart';
import 'package:deskilo/features/members/domain/client_record_disposal.dart';
import 'package:deskilo/features/members/domain/client_record_holds.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException, SupabaseClient;

import 'client_record_disposal_kit.dart';

/// The refusal [code] with its [detail].
Matcher _refused(String code, [Object? detail]) =>
    throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code).having((e) => e.details, 'detail', detail));

void main() {
  late Keeper keeper;
  late InMemoryClientRecordHolds holds;
  late DateTime now;
  var open = true;
  var me = 'ines';

  setUp(() {
    open = true;
    me = 'ines';
    now = DateTime.utc(2026, 12, 24, 23, 30);
    keeper = Keeper()
      ..keep(recordOf('ada', 'Ada Lindner', policy: policyOf(DisposalAction.erase)))
      ..keep(recordOf('eve', 'Eve Novak'));
    holds = InMemoryClientRecordHolds(records: keeper, now: () => now, timezoneOf: (_) => 'Europe/Paris', writer: () => me,
        nameOf: (_, id) => id, mayAdminister: (_) => open);
  });

  /// Places a hold on [record] under [request].
  Future<void> place(String? record, {String reason = 'Why', String request = 'p1'}) =>
      holds.place('ws-1', recordId: record, reason: reason, requestId: request);

  test('without the right every door is closed, whatever else is wrong', () async {
    open = false;
    await expectLater(holds.holds('ws-1', after: 'nonsense'), _refused(DkCode.dkn01));
    await expectLater(holds.policies('ws-1'), _refused(DkCode.dkn01));
    await expectLater(place(null, reason: ''), _refused(DkCode.dkn01));
    await expectLater(holds.release('ws-1', 'x', reason: '', requestId: 'r'), _refused(DkCode.dkn01));
    await expectLater(holds.namePolicy('ws-1', 'eve', revision: 1, policyId: 'x', requestId: 'n'), _refused(DkCode.dkn01));
  });

  test('a hold needs a record that is there and a reason of 1 to 500 characters, and stands once', () async {
    await expectLater(place('nobody'), _refused(DkCode.dkx07, 'hold_record'));
    await expectLater(place('ada', reason: '  '), _refused(DkCode.dkx07, 'hold_reason'));
    await expectLater(place('ada', reason: 'x' * 501), _refused(DkCode.dkx07, 'hold_reason'));
    await place('ada', reason: 'x' * 500); // a refused request leaves its id free
    await place('ada', reason: 'x' * 500);
    await expectLater(place('ada', request: 'p2'), _refused(DkCode.dkx07, 'hold_in_place'));
    await expectLater(place('eve'), _refused(DkCode.dkg07));
    me = 'joe';
    await expectLater(place('ada', reason: 'x' * 500), _refused(DkCode.dkg31));
    await place(null, request: 'p3');
    expect(holds.isHeld('ws-1', 'eve'), isTrue);
    expect(holds.isHeld('ws-2', 'eve'), isFalse);
  });

  test('a release needs its reason and a hold in place, and is answered again for the same request', () async {
    await place('ada');
    final id = (await holds.holds('ws-1')).items.single.id;
    Future<void> release(String request, [String reason = 'Done']) =>
        holds.release('ws-1', id, reason: reason, requestId: request);
    await expectLater(release('r1', ''), _refused(DkCode.dkx07, 'hold_reason'));
    await release('r1');
    await release('r1');
    await expectLater(release('r2'), _refused(DkCode.dkx07, 'hold_unknown'));
    expect((await holds.holds('ws-1')).items, isEmpty);
    await place('ada', request: 'p2');
    expect(holds.isHeld('ws-1', 'ada'), isTrue, reason: 'a record can be held anew');
  });

  test('pages of fifty tell holds of the same time apart, with the one on the business on the first alone', () async {
    for (var i = 0; i < 100; i++) {
      keeper.keep(recordOf('r$i', 'Client $i'));
      await place('r$i', request: 'p$i');
    }
    await place(null, request: 'business');
    final seen = <ClientRecordHold>[];
    Object? key;
    final sizes = <int>[];
    do {
      final page = await holds.holds('ws-1', after: key);
      seen.addAll(page.items);
      sizes.add(page.items.length);
      key = page.next;
    } while (key != null);
    expect(sizes, [50, 50, 1]);
    expect(seen.first.scope, HoldScope.business);
    expect({for (final h in seen) h.id}, hasLength(101));
    await expectLater(holds.holds('ws-1', after: {'id': 'x'}), _refused(DkCode.dko01, 'page_key'));
  });

  test('the policies that can be named are in force on the business\'s day, not retired, and have a period', () async {
    DisposalPolicy policy(String id, String name, {DateTime? from, int? months = 12, bool retired = false}) => DisposalPolicy(
        id: id, name: name, version: 1, effectiveFrom: from ?? DateTime(2020), periodMonths: months, retired: retired);
    keeper.policies.addAll([
      policy('b', 'beta'),
      // it is Christmas Day in Paris already
      policy('a', 'Alpha', from: DateTime(2026, 12, 25)),
      policy('t', 'Tomorrow', from: DateTime(2026, 12, 26)),
      policy('n', 'No period', months: null),
      policy('r', 'Retired', retired: true),
    ]);
    expect([for (final p in await holds.policies('ws-1')) p.id], ['a', 'b']);
  });

  test('a policy is named over the revision that was read, for a record of its kind, and once', () async {
    keeper.policies.addAll([
      DisposalPolicy(id: 'notes', name: 'Notes', version: 3, effectiveFrom: DateTime(2020), periodMonths: 12),
      DisposalPolicy(id: 'private', name: 'Private', category: ClientRecordCategory.sensitive, version: 1,
          effectiveFrom: DateTime(2020), periodMonths: 12),
    ]);
    Future<void> name(String record, {int revision = 1, String policy = 'notes', String request = 'n1'}) =>
        holds.namePolicy('ws-1', record, revision: revision, policyId: policy, requestId: request);
    await expectLater(name('nobody'), _refused(DkCode.dkn01));
    await expectLater(name('eve', revision: 2), _refused(DkCode.dko05, 'record_changed'));
    await expectLater(name('eve', policy: 'private'), _refused(DkCode.dkx06, 'policy'));
    keeper.keep(recordOf('gil', 'Gil Haas', erased: DateTime.utc(2026)));
    await expectLater(name('gil'), _refused(DkCode.dko01, 'record_archived'));
    await name('eve');
    await name('eve');
    expect(keeper.records['eve']!.revision, 2);
    expect(keeper.records['eve']!.policyVersion, 3);
    keeper.keep(recordOf('old', 'Old Files', state: ClientRecordState.archived));
    await name('old', request: 'n2');
    expect(keeper.records['old']!.policy!.id, 'notes', reason: 'an archived record takes a policy too');
  });

  test('each refusal of the server has its own meaning, and an unknown one stays unknown', () {
    expect(HoldRefusal.of(DkCode.dkx07, 'hold_unknown'), HoldRefusal.released);
    expect(HoldRefusal.of(DkCode.dkx07, 'something new'), HoldRefusal.other);
    expect(HoldRefusal.of(DkCode.dko01, 'record_archived'), HoldRefusal.erasing);
    expect(HoldRefusal.of(null, null), HoldRefusal.other);
  });

  test('the answer of the server is read as it is, with a scope of a newer one kept as unknown', () {
    final page = ClientRecordHoldsPage.fromJson({
      'items': [
        {'id': 'h1', 'scope': 'business', 'placed_by_name': null, 'placed_at': '2026-12-01T08:00:00+00:00', 'reason': 'Audit', 'record': null},
        {
          'id': 'h2', 'scope': 'record', 'placed_by_name': 'Ines', 'placed_at': '2026-12-02T08:00:00.123456+00:00', 'reason': 'Bill',
          'record': {'record_id': 'r', 'member_id': 'm', 'member_name': null, 'category': 'sensitive',
            'created_at': '2024-01-01T00:00:00+00:00', 'state': 'archived'},
        },
        {'id': 'h3', 'scope': 'branch', 'placed_by_name': 'Ines', 'placed_at': '2026-12-02T08:00:00+00:00', 'reason': 'New', 'record': null},
      ],
      'next': {'placed_at': '2026-12-02T08:00:00.123456+00:00', 'id': 'h2'},
    });
    expect([for (final h in page.items) h.scope], [HoldScope.business, HoldScope.record, HoldScope.unknown]);
    expect(page.items[1].record!.memberName, isEmpty);
    expect(page.items[2].keeps('r'), isFalse);
    expect(page.next, {'placed_at': '2026-12-02T08:00:00.123456+00:00', 'id': 'h2'});
  });

  group('the door of the server', () {
    late List<Object?> asked;

    /// The door over a server that answers every call with [status] and [body].
    SupabaseClientRecordHolds door(int status, Object? body) {
      asked = [];
      final client = SupabaseClient('http://localhost', 'anon', httpClient: MockClient((request) async {
        asked.add([request.url.pathSegments.last, jsonDecode(request.body)]);
        return http.Response(jsonEncode(body), status, request: request, headers: {'content-type': 'application/json'});
      }));
      addTearDown(client.dispose);
      return SupabaseClientRecordHolds(client);
    }

    test('passes the key of a page on as it came, and names the policy alone with the revision', () async {
      const key = {'placed_at': '2026-12-02T08:00:00.123456+00:00', 'id': 'h2'};
      await door(200, {'items': <Object?>[], 'next': null}).holds('ws', after: key);
      expect(asked.single, ['client_record_holds_v1', {'p_workspace_id': 'ws', 'p_after': key}]);
      final d = door(200, <String, Object?>{});
      await d.place('ws', recordId: null, reason: 'Audit', requestId: 'q1');
      await d.release('ws', 'h2', reason: 'Done', requestId: 'q2');
      await d.namePolicy('ws', 'r1', revision: 4, policyId: 'p1', requestId: 'q3');
      expect(asked, [
        ['client_record_hold_place_v1', {'p_workspace_id': 'ws', 'p_request_id': 'q1', 'p_record_id': null, 'p_reason': 'Audit'}],
        ['client_record_hold_release_v1', {'p_workspace_id': 'ws', 'p_request_id': 'q2', 'p_hold_id': 'h2', 'p_reason': 'Done'}],
        ['client_record_update_v1', {
          'p_workspace_id': 'ws', 'p_request_id': 'q3', 'p_record_id': 'r1', 'p_expected_revision': 4,
          'p_changes': {'retention_policy_id': 'p1'},
        }],
      ]);
    });

    test('a server without the lists is an older one, and any other failure stays what it is', () async {
      final old = door(404, {'code': PgCode.pgrstFunctionNotFound, 'message': 'not found', 'details': null, 'hint': null});
      await expectLater(old.holds('ws'), throwsA(isA<HoldsNotOnServer>()));
      await expectLater(old.policies('ws'), throwsA(isA<HoldsNotOnServer>()));
      final failing = door(400, {'code': PgCode.insufficientPrivilege, 'message': 'no', 'details': null, 'hint': null});
      await expectLater(failing.holds('ws'), _refused(PgCode.insufficientPrivilege));
    });
  });
}
