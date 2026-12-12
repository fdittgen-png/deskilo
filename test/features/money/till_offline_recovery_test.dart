// SPDX-License-Identifier: AGPL-3.0-or-later
// #4962 -- offline state the till cannot read is never reset nor replayed on its own: each fault says its kind (truncated text,
// a newer app's state, a session twice, waiting sales without their offline time, a number behind its sales, storage that does
// not answer) and the store stays as it was. A store of the first release still reads. A repair keeps the state aside first,
// then every sale it can tell apart waits once, numbering goes on after the last, and two sales under one number are held
// back. A discard keeps the state aside with the decision first; when the copy cannot be made, nothing is dropped. A newer
// app's state is never discarded.
import 'dart:convert';

import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/domain/till_offline_queue.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/offline_store_faults.dart';

const _bread = OfflinePrice(
  itemId: 'bread',
  name: 'Baguette',
  unit: 'piece',
  grossMinor: 120,
);
const _basket = [OfflineBasketLine(itemId: 'bread', quantity: '1')];
final _t0 = DateTime.utc(2026, 12, 11, 9);

void main() {
  late FaultyOfflineStore store;
  var ids = 0;

  TillOfflineQueue make() =>
      TillOfflineQueue(store: store, newRequestId: () => 'id-${++ids}');

  /// A valid state with two sales waiting in session s1, as JSON to break.
  Future<Map<String, dynamic>> twoSales() async {
    final q = make();
    await q.cachePrices(const [_bread]);
    await q.goOffline(sessionId: 's1', now: _t0);
    await q.record(
      basket: _basket,
      cashGivenMinor: 200,
      now: _t0,
      attemptId: 'a1',
    );
    await q.record(
      basket: _basket,
      cashGivenMinor: 200,
      now: _t0,
      attemptId: 'a2',
    );
    return jsonDecode(store.text!) as Map<String, dynamic>;
  }

  Map<String, dynamic> lane(Map<String, dynamic> state) =>
      (state['lanes'] as List).first as Map<String, dynamic>;

  Future<OfflineUnreadableKind> kindOf(String text) async {
    store.text = text;
    final writes = store.writes;
    try {
      await make().load();
    } on OfflineStoreUnreadable catch (e) {
      expect(store.text, text, reason: 'the store stays as it was');
      expect(store.writes, writes, reason: 'nothing is written over it');
      return e.kind;
    }
    fail('read as if it were consistent');
  }

  setUp(() {
    store = FaultyOfflineStore();
    ids = 0;
  });

  test('each fault says its kind, and the store stays as it was', () async {
    final good = await twoSales();
    final text = jsonEncode(good);
    expect(
      await kindOf(text.substring(0, text.length ~/ 2)),
      OfflineUnreadableKind.corrupt,
    );
    expect(
      await kindOf(jsonEncode({...good, 'v': 9})),
      OfflineUnreadableKind.newerVersion,
    );
    expect(
      await kindOf(
        jsonEncode({
          ...good,
          'lanes': [lane(good), lane(good)],
        }),
      ),
      OfflineUnreadableKind.inconsistent,
    );
    expect(
      await kindOf(
        jsonEncode({
          ...good,
          'lanes': [
            {...lane(good), 'offline_since': null},
          ],
        }),
      ),
      OfflineUnreadableKind.inconsistent,
    );
    expect(
      await kindOf(
        jsonEncode({
          ...good,
          'lanes': [
            {...lane(good), 'next_seq': 2},
          ],
        }),
      ),
      OfflineUnreadableKind.inconsistent,
    );
    store
      ..text = text
      ..readFails = true;
    await expectLater(
      make().load(),
      throwsA(
        isA<OfflineStoreUnreadable>().having(
          (e) => e.kind,
          'kind',
          OfflineUnreadableKind.unavailable,
        ),
      ),
    );
  });

  test(
    'a store of the first release still reads, and its sales wait',
    () async {
      store.text = jsonEncode({
        'v': 1,
        'session_id': 's1',
        'next_seq': 2,
        'offline_since': _t0.toIso8601String(),
        'prices': [_bread.toJson()],
        'sales': [
          (await twoSales().then((s) => (lane(s)['sales'] as List).first)),
        ],
      });
      final q = make();
      await q.load();
      expect(q.pendingCount, 1);
    },
  );

  test('a repair keeps the state aside, every sale once, numbers after the last, two under one number held back', () async {
    final good = await twoSales();
    final sales = lane(good)['sales'] as List;
    final broken = jsonEncode({
      ...good,
      'lanes': [
        {...lane(good), 'next_seq': 1, 'offline_since': null},
        {
          ...lane(good),
          'sales': [
            sales.first,
            {...sales.last as Map, 'request_id': 'other'},
          ],
        },
      ],
    });
    store.text = broken;
    final q = make();
    final repair = await q.repairInconsistent(decidedBy: 'manager-1');
    expect(
      store.aside.single.$1,
      broken,
      reason: 'the state as it was is kept first',
    );
    expect(
      jsonDecode(store.aside.single.$2),
      containsPair('decision', 'repair'),
    );
    expect(repair.held, 2, reason: 'two different sales under number 2');
    expect(q.pending.map((s) => s.requestId), ['a1']);
    expect(repair.kept, 1);
    final next = await q.record(
      basket: _basket,
      cashGivenMinor: 200,
      now: _t0,
      attemptId: 'a3',
    );
    expect(next.seq, 3);
    expect(q.offlineSince, isNotNull);
  });

  test('a discard keeps the state aside with the decision first; without room for the copy nothing is dropped', () async {
    final good = await twoSales();
    final broken = jsonEncode({
      ...good,
      'lanes': [
        {...lane(good), 'next_seq': 1},
      ],
    });
    store
      ..text = broken
      ..asideFails = true;
    await expectLater(
      make().discardUnreadable(decidedBy: 'manager-1'),
      throwsA(isA<StateError>()),
    );
    expect(store.text, broken);
    store.asideFails = false;
    await make().discardUnreadable(decidedBy: 'manager-1');
    expect(store.text, isNull);
    expect(store.aside.single.$1, broken);
    final note = jsonDecode(store.aside.single.$2) as Map;
    expect(note, {
      'decision': 'discard',
      'kind': 'inconsistent',
      'decided_by': 'manager-1',
      'known_pending': 2,
    });
  });

  test("a newer app's state is never discarded, nor repaired", () async {
    final good = await twoSales();
    final newer = jsonEncode({...good, 'v': 9});
    store.text = newer;
    await expectLater(
      make().discardUnreadable(),
      throwsA(isA<OfflineRecoveryRefused>()),
    );
    await expectLater(
      make().repairInconsistent(),
      throwsA(isA<OfflineRecoveryRefused>()),
    );
    expect(store.text, newer);
    expect(store.aside, isEmpty);
  });
}
