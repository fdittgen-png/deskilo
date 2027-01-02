// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business of the Demo that charges no VAT, in the server's rules: no rate it keeps applies to what it invoices, and it is
// used again on the day the business charges VAT.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// The invoice for two hours at 100.00 by a business under [regime] that keeps a default rate of 20 %.
Future<Invoice> _invoice(String regime) async {
  final spaces = FakeWorkspaceRepository.withWorkspace(countryCode: 'FR');
  spaces.workspaces[0] = spaces.workspaces.first.copyWith(vatRegime: regime);
  final money = DemoMoney()..vatRates = const [VatRate(id: 'v-20', label: 'Standard', percent: 20, isDefault: true)];
  final commands = money.standaloneInvoiceCommands..business = spaces;
  final door = demoProjects(() => commands, FakePurchaseRepository.new);
  await door('ws-1', 'create', {
    'id': 'p-1', 'title': 'Website', 'category': null, 'category_id': null, 'customer': 'c-1', //
    'starts': '2026-05-01', 'ends': null, 'hours': null, 'budget': null,
  });
  await door('ws-1', 'add', {
    'project': 'p-1', 'id': 'a', 'kind': 'Time', 'label': 'Work', 'day': '2026-05-13', 'minutes': 120, 'sell': '100', //
  });
  final draft = (await door('ws-1', 'invoice', {'project': 'p-1', 'request_id': 'r-1'}))['draft_id']! as String;
  final issued = await commands.issue(
    workspaceId: 'ws-1',
    draftId: draft,
    revision: commands.drafts[draft]!.revision,
    requestId: 'issue',
  );
  return money.invoices.firstWhere((i) => i.id == issued.invoiceId);
}

void main() {
  for (final (regime, category, vat) in [('not_subject', 'O', 0), ('exempt', 'E', 0), ('vat_registered', 'S', 4000)]) {
    test('two hours at 100.00 under $regime are invoiced with ${vat ~/ 100} of VAT', () async {
      final invoice = await _invoice(regime);
      final total = invoice.vatTotals.single;
      expect((total.category, total.netCents, total.vatCents), (category, 20000, vat));
    });
  }
}
