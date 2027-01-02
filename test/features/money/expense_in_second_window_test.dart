// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A member hands in an expense in one window; the page of the bills that stands open in the owner's window shows it within
// the usual delay. The server files the expense as a bill in the same step in which it writes the event the feed carries.
import 'dart:async';

import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/realtime/realtime_providers.dart';
import 'package:deskilo/core/realtime/realtime_sync.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = Workspace(
  id: 'ws-1',
  name: 'Atelier Lumi',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'GOODCODE22',
);

/// The live feed both windows hear.
class _Sync implements RealtimeSync {
  final feed = StreamController<String>.broadcast();

  @override
  Stream<String> watch(String workspaceId) => feed.stream;

  @override
  Stream<String> watchAccount() => const Stream.empty();
}

/// The server's bills: an expense handed in is filed here.
class _Server implements PurchaseRepository {
  final bills = <PurchaseSummary>[];

  @override
  Future<List<PurchaseSummary>> fetchPurchases(String workspaceId) async => [...bills];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('the open window of the owner shows the expense a member handed in elsewhere', (tester) async {
    final sync = _Sync();
    final server = _Server();
    final container = ProviderContainer(
      overrides: [
        ...realtimeWiringFromApp,
        ...realtimeSyncOverrides(sync),
        purchaseRepositoryProvider.overrideWithValue(server),
        currentWorkspaceProvider.overrideWith((ref) async => _ws),
      ],
    );
    addTearDown(container.dispose);
    container
      ..listen(realtimeInvalidatorProvider(RealtimeTarget.workspace), (_, _) {})
      ..listen(purchasesProvider('ws-1'), (_, _) {});
    await container.read(realtimeInvalidatorProvider(RealtimeTarget.workspace).future);
    expect(await container.read(purchasesProvider('ws-1').future), isEmpty);

    server.bills.add(
      const PurchaseSummary(
        id: 'p1',
        kind: PurchaseKind.memberReceipt,
        state: PurchaseState.pending,
        category: 'office',
        reference: 'Ink',
        currency: 'EUR',
        grossCents: 1250,
      ),
    );
    sync.feed.add('events');
    await tester.pump(kRealtimeDebounce + const Duration(milliseconds: 10));
    await tester.pump();

    expect(container.read(purchasesProvider('ws-1')).value?.single.reference, 'Ink');
  });

  test('the bills still go by their age too: what else changes them comes with no event', () {
    expect(readsWithoutFeed, containsAll([purchasesProvider, payablesProvider, toPayProvider]));
  });

  test('so do the customers, whose own changes no feed reports', () {
    expect(readsWithoutFeed, containsAll([billingCustomersProvider, billingCustomersWithOneTimeProvider]));
  });
}
