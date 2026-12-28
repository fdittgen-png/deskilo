// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4967 -- the offline sales on the storage the app really uses: the browser's in test/browser/till_offline_store_web_test.dart
// (every run of the checks), a phone's or a computer's in integration_test/till_offline_store_test.dart (started by hand).
// The rules themselves are tested on a store in memory; here it is the platform that has to keep its word.
import 'dart:convert';

import 'package:deskilo/core/backend/auth_secret_store.dart';
import 'package:deskilo/features/money/data/secure_offline_store.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/domain/till_offline_queue.dart';
import 'package:flutter_test/flutter_test.dart';

import 'offline_sync_server.dart';

const _basket = [OfflineBasketLine(itemId: 'bread', quantity: '1')];
final _t0 = DateTime.utc(2026, 12, 28, 9);
const _secrets = PlatformAuthSecretStore();

/// Runs the cases on the platform's store. Each keeps its state under a business of its own and takes it out again.
void runOfflineStoreCases() {
  var cases = 0;
  var ids = 0;

  /// A store as one open copy of the app has it; two of them are two tabs.
  SecureOfflineStore copy(String workspace) =>
      SecureOfflineStore(_secrets, installation: 'offline-store-test', workspaceId: workspace, tillId: 'till', turns: {});
  TillOfflineQueue app(String workspace) => TillOfflineQueue(store: copy(workspace), newRequestId: () => 'id-${++ids}');

  Future<String> started() async {
    final workspace = 'case-${++cases}';
    final store = copy(workspace);
    Future<void> clear() async {
      await store.wipe();
      // a repair keeps one copy aside, with its note
      await _secrets.delete('${store.entry}.aside.1');
      await _secrets.delete('${store.entry}.aside.1.note');
    }

    await clear(); // what a run that was stopped left on the device
    addTearDown(clear);
    final queue = app(workspace);
    await queue.cachePrices(const [OfflinePrice(itemId: 'bread', name: 'Baguette', unit: 'piece', grossMinor: 120)]);
    await queue.goOffline(sessionId: 'session', now: _t0);
    return workspace;
  }

  Future<OfflineSale> sell(TillOfflineQueue queue) => queue.record(basket: _basket, cashGivenMinor: 200, now: _t0);

  test('sales are there after the app is opened again, and gone once they are sent', () async {
    final workspace = await started();
    final first = app(workspace);
    final made = [await sell(first), await sell(first)];

    final opened = app(workspace);
    await opened.load();
    expect([for (final s in opened.pending) s.requestId], [for (final s in made) s.requestId]);
    expect(opened.deviceId, made.first.deviceId);

    final server = OfflineSyncServer(prices: {'bread': 120})..open('session');
    await opened.sync(server, workspaceId: workspace, minorDigits: 2);
    final after = app(workspace);
    await after.load();
    expect((after.pendingCount, server.receipts, server.cashMinor), (0, 2, 240));
  });

  test('two open copies selling at once: every sale is kept, each under its own number', () async {
    final workspace = await started();
    final tabs = [app(workspace), app(workspace)];
    final made = <String>{};
    await Future.wait([
      for (final tab in tabs)
        () async {
          for (var i = 0; i < 5; i++) {
            made.add((await sell(tab)).requestId);
          }
        }(),
    ]);
    final opened = app(workspace);
    await opened.load();
    expect({for (final s in opened.pending) s.requestId}, made);
    expect({for (final s in opened.pending) s.seq}, {for (var n = 1; n <= 10; n++) n});
  });

  test('a state that does not add up is repaired: each sale once, after a copy was kept aside', () async {
    final workspace = await started();
    final queue = app(workspace);
    await sell(queue);
    await sell(queue);
    // the first sale is written twice, as an interrupted write of an older app could leave it
    final store = copy(workspace);
    final state = jsonDecode((await store.read())!) as Map<String, Object?>;
    final lane = (state['lanes']! as List<Object?>).single! as Map<String, Object?>;
    final sales = lane['sales']! as List<Object?>;
    sales.add(sales.first);
    await store.write(jsonEncode(state));

    final opened = app(workspace);
    await expectLater(opened.load(), throwsA(isA<OfflineStoreUnreadable>().having((e) => e.kind, 'kind', OfflineUnreadableKind.inconsistent)));
    final repair = await opened.repairInconsistent(decidedBy: 'manager');
    expect((repair.kept, repair.held), (2, 0));
    final after = app(workspace);
    await after.load();
    expect(after.pendingCount, 2);
  });
}
