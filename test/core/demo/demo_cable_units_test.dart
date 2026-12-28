// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4442 -- the Demo business buys installation cable by the km and counts and sells it by the metre: the business's
// general conversion says 1 km is exactly 1000 m, the 2 km received are 2000 m in stock, the 25 m sold leave 1975 m,
// and a sale on an invoice is priced per metre in exact minor units and moves its metres out of the main store.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/data/money/demo_standalone_invoice_commands.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/stock/domain/unit_conversions.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/real_async.dart';

const _cable = 'demo-item-cable';
const _main = 'demo-place-main';

void main() {
  group('the Demo reference business', () {
    test('counts and sells the installation cable in metres', () async {
      final config = DemoStockConfigCommands(demoFirstSpaceId);
      final ledger = DemoStockLedger(demoFirstSpaceId, config);
      expect(ledger.itemOf(_cable)?.name, 'Installation cable');
      expect(ledger.itemOf(_cable)?.unit, 'm');
      final item = (await config.item(demoFirstSpaceId, _cable))!;
      expect(item.inventoryUnit, 'm');
      expect(item.units, isEmpty, reason: 'no unit of its own: the general conversion serves');
    });

    test('defines 1 km as exactly 1000 m among its conversions', () async {
      final rows = await DemoUnitConversions().conversions(demoFirstSpaceId);
      final km = rows.singleWhere((c) => c.joins('km', 'm'));
      expect((km.fromUnit, km.toUnit, km.factorNum, km.factorDen), ('km', 'm', 1000, 1));
      final factor = unitFactor(from: 'km', to: 'm', inventoryUnit: 'm', general: rows);
      expect((factor?.num, factor?.den), (1000, 1));
    });

    test('received 2 km of cable as 2000 m, and the 25 m sold leave 1975 m at the main store', () {
      final ledger = DemoStockLedger(demoFirstSpaceId, DemoStockConfigCommands(demoFirstSpaceId), null, null, DemoUnitConversions());
      final cable = ledger.movements.where((m) => m.itemId == _cable).toList();
      final receipt = cable.singleWhere((m) => m.reason == 'receipt');
      expect((receipt.enteredQuantity.text, receipt.enteredUnit), ('2', 'km'));
      expect((receipt.quantity.text, receipt.unit), ('2000', 'm'));
      final sale = cable.singleWhere((m) => m.reason == 'sale');
      expect((sale.quantity.text, sale.unit, sale.fromLocationId), ('25', 'm', _main));
      expect(ledger.balance(_cable, _main).text, '1975');
      expect(ledger.inInventoryUnit(_cable, 'km', ExactQuantity.parse('2'))?.text, '2000');
    });
  });

  group('a cable sale on an invoice', () {
    late ProviderContainer container;
    late DemoStockLedger ledger;
    late DemoStandaloneInvoiceCommands commands;
    late DemoFixture fixture;
    late String customer;
    const workspaceId = demoLondonSpaceId;

    setUp(() async {
      fixture = DemoFixture.build();
      // #4561: the issue takes the goods out here, as it does with goods deliveries off
      container = ProviderContainer(overrides: [...demoOverrides(fixture), goodsOnDeliveryProvider.overrideWithValue(false)])..listen(currentWorkspaceProvider, (_, _) {});
      await container.read(currentWorkspaceProvider.future);
      container.read(activeWorkspaceIdProvider.notifier).activate(workspaceId);
      expect((await container.read(currentWorkspaceProvider.future))?.id, workspaceId);
      await untilReal(
        () async => (await container.read(invoiceQueriesProvider).fetchInvoices(workspaceId)).isNotEmpty,
        what: 'the demo archive',
      );
      // one at home: goods for a customer abroad are not invoiced
      final british = {for (final p in fixture.profiles.profiles) if (p.countryCode == 'GB') p.id};
      customer = (await container.read(workspaceMembersProvider.future))
          .firstWhere((m) => !m.isKiosk && british.contains(m.userId))
          .id;
      // the reference business's ledger, as the Demo seeds it: 1975 m of cable at the main store
      ledger = DemoStockLedger(workspaceId, DemoStockConfigCommands(workspaceId), null, null, DemoUnitConversions());
      commands = container.read(standaloneInvoiceCommandsProvider) as DemoStandaloneInvoiceCommands..goods = ledger;
    });
    tearDown(() => container.dispose());

    StandaloneDraft cableIn(String unit, String quantity, String price) => StandaloneDraft(
      subjectMemberId: customer,
      serviceDate: fixture.seededAt,
      dueOn: fixture.seededAt.add(const Duration(days: 30)),
      lines: [
        StandaloneLine(
          description: 'Installation cable',
          quantity: quantity,
          unitCode: unit,
          unitLabel: unit,
          unitPrice: price,
          supply: 'goods',
          itemId: _cable,
        ),
      ],
    );

    Future<({int net, String issued})> issue(StandaloneDraft draft, String request) async {
      final saved = await commands.saveDraft(workspaceId: workspaceId, draft: draft);
      final preview = await commands.preview(workspaceId: workspaceId, draftId: saved.draftId, revision: saved.revision);
      expect(preview.missing, isEmpty);
      final done = await commands.issue(workspaceId: workspaceId, draftId: saved.draftId, revision: saved.revision, requestId: request);
      return (net: preview.vatTotals.single.netCents, issued: done.invoiceId);
    }

    test('40 m at 1.35 per metre come to exactly 5400 minor units net and leave 1935 m', () async {
      expect(ledger.balance(_cable, _main).text, '1975');
      final sold = await issue(cableIn('m', '40', '1.35'), 'req-cable-m');
      expect(sold.net, 5400);
      expect(ledger.balance(_cable, _main).text, '1935');
      expect(ledger.movements.first.causes, {'invoice': sold.issued});
    });

    test('a line of 0.01 km moves 10 m out of the store', () async {
      await issue(cableIn('km', '0.01', '1350'), 'req-cable-km');
      expect(ledger.balance(_cable, _main).text, '1965');
    });
  });
}
