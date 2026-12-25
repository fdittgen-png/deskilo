// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A visitor of the Demo takes a file back: its customers and suppliers go to the archive, its items are switched off and
// its opening stock leaves by a movement against it. What the Demo's own documents name stays.
import 'package:deskilo/core/demo/data/demo_take_on_domain.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_space_pick.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = demoFirstSpaceId;

void main() {
  late DemoFixture fixture;
  late ProviderContainer container;
  var requests = 0;

  InMemoryTakeOnRepository files() => container.read(takeOnRepositoryProvider) as InMemoryTakeOnRepository;

  /// Hands [lines] of [kind] over, checks and adds them, and answers the id of the file.
  Future<String> bring(TakeOnKind kind, List<Map<String, String>> lines, {String mark = 'a'}) async {
    final file = TakeOnFile(
      kind: kind,
      name: 'example.xlsx',
      sha256: '$mark-${kind.wire}',
      lines: [for (final (i, values) in lines.indexed) TakeOnLine(i + 2, values)],
    );
    // a request of its own each time, as the page hands a file over that was taken back
    final request = 'request-${++requests}';
    final id = (await files().stage(_ws, file, requestId: request)).batchId;
    await files().check(_ws, id);
    final now = await files().apply(_ws, id);
    expect((now.state, now.written), (TakeOnState.applied, lines.length));
    return id;
  }

  Future<List<String?>> records(String id) async => [for (final row in await files().allLines(_ws, id)) row.recordId];

  Future<List<BillingParty>> customers() async {
    container.invalidate(billingCustomersProvider(_ws));
    return container.read(billingCustomersProvider(_ws).future);
  }

  Future<List<Supplier>> suppliers() async {
    container.invalidate(suppliersProvider(_ws));
    return container.read(suppliersProvider(_ws).future);
  }

  setUp(() async {
    fixture = DemoFixture.build();
    container = ProviderContainer(overrides: demoOverrides(fixture))
      ..listen(currentWorkspaceProvider, (_, _) {})
      ..listen(myPermissionsProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    await pumpEventQueue();
  });

  test('customers go to the archive, and the same file brings the same ones back with what it says', () async {
    final lines = [
      {'key': '1', 'company': 'Oakhurst', 'vat_id': 'DE129273398'},
      {'key': '2', 'company': 'Elmhurst'},
    ];
    final id = await bring(TakeOnKind.customers, lines);
    final made = await records(id);
    final (:standing, :inUse) = await files().undo(_ws, id);
    expect((standing.state, standing.written, inUse), (TakeOnState.undone, 0, null));
    final before = await customers();
    expect({for (final c in before.where((c) => made.contains(c.subjectId))) c.archived}, {true});

    await bring(TakeOnKind.customers, lines);
    expect(await records(id), made);
    // a corrected file is another file and the same customers
    await files().undo(_ws, id);
    final corrected = await bring(TakeOnKind.customers, [
      lines.first,
      {...lines.last, 'city': 'Leeds'},
    ], mark: 'b');
    expect(await records(corrected), made);
    final after = await customers();
    expect(after.length, before.length);
    final elmhurst = after.singleWhere((c) => c.subjectId == made.last);
    expect((elmhurst.archived, elmhurst.draft.city), (false, 'Leeds'));
  });

  test('a customer with a quote keeps the whole file and is named', () async {
    final id = await bring(TakeOnKind.customers, [
      {'key': '1', 'company': 'Oakhurst'},
      {'key': '2', 'company': 'Elmhurst'},
    ]);
    final made = await records(id);
    fixture.stores
        .at(DemoSpaceKey.of(_ws))
        .customerQuotes
        .seedSent(
          _ws,
          subjectId: made.last!,
          lines: const [],
          issuedOn: fixture.seededAt,
          validUntil: fixture.seededAt.add(const Duration(days: 30)),
        );
    final (:standing, :inUse) = await files().undo(_ws, id);
    expect((standing.state, standing.written), (TakeOnState.applied, 2));
    final named = inUse!.records.single;
    expect((inUse.count, named.line, named.key, named.recordId), (1, 3, '2', made.last));
    expect(named.usedBy, {TakeOnUse.quote});
    expect((await customers()).where((c) => made.contains(c.subjectId) && c.archived), isEmpty);
  });

  test('suppliers go to the archive and come back; one with a purchase document is in use', () async {
    final lines = [
      {'key': '1', 'name': 'Oakhurst', 'number': 'E-7'},
    ];
    final id = await bring(TakeOnKind.suppliers, lines);
    final made = (await records(id)).single;
    await files().undo(_ws, id);
    expect((await suppliers()).singleWhere((s) => s.id == made).isActive, isFalse);
    await bring(TakeOnKind.suppliers, lines);
    final again = (await suppliers()).singleWhere((s) => s.id == made);
    expect((again.isActive, again.number), (true, 'E-7'));

    final buying = fixture.stores.at(DemoSpaceKey.of(_ws)).buying.purchases;
    buying.add(
      PurchaseDetail(
        summary: PurchaseSummary(
          id: 'bill-oakhurst',
          kind: PurchaseKind.bill,
          state: PurchaseState.draft,
          category: buying.held.first.summary.category,
          reference: 'R-1',
          currency: 'EUR',
          supplierId: made,
        ),
        revision: 1,
        lines: const [],
        sources: const [],
      ),
    );
    expect((await files().undo(_ws, id)).inUse!.records.single.usedBy, {TakeOnUse.purchase});
  });

  test(
    'the stock leaves by a movement against it, then its item is switched off, and both can be brought again',
    () async {
      final itemLines = [
        {'key': 'CH-1', 'name': 'Folding chair', 'unit': 'piece', 'price': '30'},
      ];
      final shelfLines = [
        {'item': 'CH-1', 'place': 'MAIN', 'quantity': '14', 'unit_cost': '22.00'},
      ];
      final items = await bring(TakeOnKind.items, itemLines);
      final item = (await records(items)).single;
      Future<int> worth() async => (await container.read(stockTraceReaderProvider).valuation(_ws)).knownTotalMinor;
      Future<bool> active() async {
        container.invalidate(stockItemsProvider(_ws));
        return (await container.read(stockItemsProvider(_ws).future)).singleWhere((i) => i.id == item).active;
      }

      final before = await worth();
      final shelves = await bring(TakeOnKind.stock, shelfLines);
      expect(await worth() - before, 30800);
      expect((await files().undo(_ws, items)).inUse!.records.single.usedBy, {TakeOnUse.stock});

      expect((await files().undo(_ws, shelves)).standing.state, TakeOnState.undone);
      expect(await worth(), before);
      expect((await files().undo(_ws, items)).standing.state, TakeOnState.undone);
      expect(await active(), isFalse);

      await bring(TakeOnKind.items, itemLines);
      expect((await records(items)).single, item);
      expect(await active(), isTrue);
      await bring(TakeOnKind.stock, shelfLines);
      expect(await worth() - before, 30800);
    },
  );
}
