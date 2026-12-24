// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whom the Demo's businesses buy their goods from: an order made from the reorder page goes to a supplier they have.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_reorder.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/demo/seed/demo_party_seed.dart';
import 'package:deskilo/core/demo/seed/purchasing/demo_purchase_suppliers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (business, list) in [
    ('the reference business', demoSuppliersWithParties(demoPurchaseSuppliers)),
    (
      'a shop with one supplier',
      FakeSupplierRepository()..suppliers.add(const Supplier(id: 'shop-roaster', number: '1', name: 'The roaster')),
    ),
  ]) {
    test('every supplier an article or a reorder proposal of $business names is an active one of its list', () async {
      final active = {for (final s in list.suppliers) if (s.isActive) s.id: s.name};
      final config = DemoStockConfigCommands('ws-1')..purchasing = list;
      final proposed = await DemoStockReorder('ws-1', DemoStockLedger('ws-1', config), config).replenishment('ws-1');
      final articles = await config.mappings('ws-1');
      expect(articles, isNotEmpty);
      expect(proposed.groups, isNotEmpty);
      expect(active.keys, containsAll({for (final m in articles) m.supplierId}));
      for (final g in proposed.groups) {
        expect(g.supplierName, active[g.supplierId], reason: g.supplierId);
      }
      expect({for (final s in await config.suppliers('ws-1')) s.id: s.name}, {for (final s in list.suppliers) s.id: s.name});
    });
  }
}
