// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an item made of others costs in the Demo's item figures, by the server's rule: its components, all of them or
// none, in the unit the stock keeps them in; what left as itself at its own cost. Then the Demo's own gift set.
import 'package:deskilo/core/demo/data/demo_sold_parts.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/item_kpi_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_pick.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/workspace/domain/kpi_items.dart';
import 'package:deskilo/features/workspace/providers/item_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// From this day on a box is two cups and 200 g of tea; before it a box was sold as itself.
final _composedFrom = DateTime(2025, 3, 10);

class _Box implements DemoMadeOf {
  const _Box({this.unread});

  /// The component whose unit nobody converts any more.
  final String? unread;

  @override
  bool composed(String itemId, {DateTime? day}) => itemId == 'box';

  @override
  ({List<DemoPart> parts, String? unread}) partsOf(String itemId, ExactQuantity quantity, DateTime day) {
    if (itemId != 'box' || day.isBefore(_composedFrom)) {
      return (parts: [(itemId: itemId, variantId: null, quantity: quantity, revision: null)], unread: null);
    }
    if (unread != null) return (parts: const [], unread: unread);
    ExactQuantity times(int micro) => ExactQuantity.fromMicro(quantity.micro * BigInt.from(micro) ~/ BigInt.from(1000000));
    return (
      parts: [
        (itemId: 'cup', variantId: null, quantity: times(2000000), revision: 1),
        (itemId: 'tea', variantId: null, quantity: times(200000), revision: 1),
      ],
      unread: null,
    );
  }
}

/// Tea is kept in kilograms and may be bought in grams; every other unit is unknown.
ExactQuantity? _inStockUnit(String item, String unit, ExactQuantity quantity) => switch (unit) {
  'kg' || 'piece' => quantity,
  'g' => ExactQuantity.fromMicro(quantity.micro ~/ BigInt.from(1000)),
  _ => null,
};

/// An approved bill of one line dated [dated].
PurchaseDetail _bill(String item, double quantity, String unit, int cents, {DateTime? dated}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: 'bill-$item',
    supplierId: 'supplier',
    kind: PurchaseKind.bill,
    state: PurchaseState.approved,
    category: '',
    reference: 'bill-$item',
    currency: 'EUR',
    grossCents: cents,
    originalDate: dated ?? DateTime(2025, 2, 10),
    receivedOn: dated ?? DateTime(2025, 2, 10),
  ),
  revision: 1,
  sources: const [],
  supplierName: 'Supplier',
  lines: [
    PurchaseLine(
      lineNo: 1,
      description: item,
      grossCents: cents,
      netCents: cents,
      taxCents: 0,
      recoverableTaxCents: 0,
      serviceId: item,
      quantity: quantity,
      unit: unit,
    ),
  ],
);

/// An invoice of [units] of [label] for [cents], without VAT.
Invoice _invoice(String id, DateTime at, String label, int units, int cents) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'member-2',
  number: id,
  issuedAt: at,
  period: yearMonth(at.year, at.month),
  title: 'T',
  lines: [InvoiceLine(label: label, quantity: units, amountCents: cents)],
  totalCents: cents,
  currency: 'EUR',
  memberName: 'Name',
  memberAddress: '',
  workspaceName: 'Items',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 's',
  kind: InvoiceKind.usage,
);

/// The figures of March 2025 after [bills], with three boxes sold as sets for 60.00 and what else was [sold].
Future<ItemMarginsKpi> _march(List<PurchaseDetail> bills, {DemoMadeOf madeOf = const _Box(), List<Invoice> sold = const []}) {
  final purchases = FakePurchaseRepository();
  bills.forEach(purchases.add);
  return DemoItemKpiRepository(
    purchases: purchases,
    invoices: () => [_invoice('i1', DateTime(2025, 3, 31), 'Box', 3, 6000), ...sold],
    services: () => [
      for (final (id, name) in [('box', 'Box'), ('cup', 'Cup'), ('tea', 'Tea')])
        ServiceItem(id: id, workspaceId: 'ws-1', name: name, priceCents: 100, active: true),
    ],
    now: DateTime(2026, 11, 4),
    madeOf: madeOf,
    inStockUnit: _inStockUnit,
  ).quality('ws-1', fromMonth: '2025-03', toMonth: '2025-03');
}

void main() {
  final cups = _bill('cup', 10, 'piece', 4000);
  // two kilograms, bought in grams: 10.00 a kilogram
  final tea = _bill('tea', 2000, 'g', 2000);

  test('a composed item costs what its components cost, in the unit they are kept in', () async {
    final k = await _march([cups, tea]);
    // six cups at 4.00 and 600 g of tea at 10.00 a kilogram
    expect(k.products.single, (
      itemId: 'box', item: 'Box', units: 3.0, revenueMinor: 6000, unitCostMinor: 1000, costMinor: 3000, marginMinor: 3000, //
    ));
    expect((k.uncosted, k.productMarginMinor), (0, 3000));
  });

  test('boxes sold before the composition keep their own cost beside the sets', () async {
    final before = _invoice('i0', DateTime(2025, 3, 5), 'Box', 1, 2000);
    final k = await _march([cups, tea, _bill('box', 2, 'piece', 3000)], sold: [before]);
    expect((k.products.single.costMinor, k.products.single.unitCostMinor), (3000 + 1500, 1125));
    final unknown = await _march([cups, tea], sold: [before]);
    expect((unknown.products.single.costMinor, unknown.uncosted), (null, 1), reason: 'the box itself was never bought');
  });

  test('one component without a cost leaves the cost and the margin unknown, never a part of it', () async {
    for (final (why, bills, madeOf) in [
      ('the tea was never bought', [cups], const _Box()),
      ('the bill of the tea names a unit nobody converts', [cups, _bill('tea', 4, 'sack', 2000)], const _Box()),
      ('a component has no conversion any more', [cups, tea], const _Box(unread: 'tea')),
    ]) {
      final k = await _march(bills, madeOf: madeOf);
      final box = k.products.single;
      expect((box.unitCostMinor, box.costMinor, box.marginMinor, k.uncosted), (null, null, null, 1), reason: why);
    }
  });

  test('the gift set of the Demo gets its cost from the mugs and the beans once both are on a bill', () async {
    final fixture = DemoFixture.build(now: DateTime.utc(2026, 11, 2, 10));
    final home = fixture.space(DemoSpaceKey.home);
    final workspace = fixture.workspaces.workspaces.first;
    final container = ProviderContainer(
      overrides: [...demoOverrides(fixture), currentWorkspaceProvider.overrideWith((ref) async => workspace)],
    );
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    Future<ItemMarginsKpi> read() => container
        .read(itemKpiRepositoryProvider)
        .quality(workspace.id, fromMonth: '2026-10', toMonth: '2026-10');
    await read(); // opens the stock, which writes its own sales first
    final set = home.money.services.firstWhere((s) => s.id == DemoStockLedger.coffeeSetId);
    home.money.invoices.add(_invoice('set-1', DateTime(2026, 10, 15), set.name, 4, 9200));

    final unknown = (await read()).products.firstWhere((p) => p.itemId == set.id);
    expect((unknown.costMinor, unknown.marginMinor), (null, null), reason: 'no bill of the Demo names the mugs');

    fixture.stores.at(DemoSpaceKey.home).buying.purchases.add(
      _bill('demo-item-mugs', 10, 'piece', 3000, dated: DateTime(2026, 10, 2)),
    );
    final k = await read();
    final sold = k.products.firstWhere((p) => p.itemId == set.id);
    // eight mugs at 3.00, and four times 255 g of the beans the Demo bought at 0.90 a kilogram
    expect((sold.costMinor, sold.marginMinor), (2492, 9200 - 2492));
  });
}
