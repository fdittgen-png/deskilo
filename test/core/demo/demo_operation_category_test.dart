// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's French business says on its invoices whether they bill goods, services or both, as a real one does.
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/real_async.dart';

const _goods = StandaloneLine(
  description: 'Cable', quantity: '10', unitCode: 'm', unitLabel: 'm', unitPrice: '1.35',
  supply: 'goods', itemId: 'demo-item-cable',
);
const _room = StandaloneLine(description: 'Room', quantity: '1', unitCode: 'piece', unitLabel: 'pc', unitPrice: '50', supply: 'property');
const _typed = StandaloneLine(description: 'Installation', quantity: '1', unitCode: 'piece', unitLabel: 'pc', unitPrice: '50');

void main() {
  test('goods, services, both, a credit note, a month, and nothing for a typed line', () async {
    final fixture = DemoFixture.build(now: demoAt(2026, 12, 28, 10));
    final container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    container.read(activeWorkspaceIdProvider.notifier).activate(demoFirstSpaceId);
    final commands = container.read(standaloneInvoiceCommandsProvider);
    final money = fixture.space(DemoSpaceKey.home).money;
    await untilReal(() async => money.invoices.any((i) => i.creditOfInvoiceId != null && i.source == 'standalone'),
        what: 'the credited goods of the seed');
    final day = DateTime(2026, 12, 28);

    Invoice byId(String id) => money.invoices.firstWhere((i) => i.id == id);

    /// Issues [lines] to a member.
    Future<Invoice> issue(List<StandaloneLine> lines) async {
      final saved = await commands.saveDraft(
        workspaceId: demoFirstSpaceId,
        draft: StandaloneDraft(subjectMemberId: 'member-2', serviceDate: day, dueOn: day, lines: lines),
      );
      final issued = await commands.issue(
        workspaceId: demoFirstSpaceId, draftId: saved.draftId, revision: saved.revision, requestId: 'visit-${saved.draftId}',
      );
      return byId(issued.invoiceId);
    }

    /// The category the paper of [invoice] states, '' when it states none.
    String said(Invoice invoice) {
      final paper = invoiceReportData(
        const ReportStrings(), invoice,
        proforma: false, copy: false, reference: ActiveTaxReference.current,
        workspace: fixture.workspaces.workspaces.firstWhere((w) => w.id == demoFirstSpaceId),
      );
      return '${paper['special_mentions'] ?? ''}'.split('\n').where((l) => l.startsWith('Catégorie')).join();
    }

    final sold = await issue(const [_goods]);
    expect(said(sold), "Catégorie de l'opération : livraison de biens.");
    expect(said(await issue(const [_room])), "Catégorie de l'opération : prestation de services.");
    expect(said(await issue(const [_goods, _room])), "Catégorie de l'opération : livraison de biens et prestation de services.");
    expect(said(await issue(const [_goods, _typed])), isEmpty);
    expect(said(await issue([_room, _typed.withSells('goods')])), "Catégorie de l'opération : livraison de biens et prestation de services.");
    expect(said(await issue([_typed.withService('demo-service')])), "Catégorie de l'opération : prestation de services.");
    await expectLater(
      issue([_typed.withSells('something else')]),
      throwsA(isA<PostgrestException>().having((e) => e.details, 'the missing part', contains('line_1_sells'))),
      reason: 'another word is refused as the server refuses it',
    );

    final credit = await commands.issueCreditNote(
      workspaceId: demoFirstSpaceId, invoiceId: sold.id, requestId: 'credit-1',
      lines: [(lineId: creditableLines(sold, money.invoices).first.lineId, quantity: '1')],
    );
    expect(said(byId(credit.invoiceId)), "Catégorie de l'opération : livraison de biens.");

    LedgerEntry charge(String id, LedgerCategory category) => LedgerEntry(
      id: id, memberId: 'member-3', kind: LedgerKind.charge, category: category, amountCents: 1000,
      description: id, period: '2026-12', createdAt: day,
    );
    money.ledger.addAll([charge('Ten coffees', LedgerCategory.package), charge('Something of the list', LedgerCategory.service)]);
    final lines = {for (final l in money.derivedLines('member-3', '2026-12')) l.label: l.sells};
    expect([lines['Ten coffees'], lines['Something of the list']], ['service', ''],
        reason: 'a package is a service; the ledger does not name the article of the other charge');

    final month = byId(await money.invoiceCommands.createInvoice(workspaceId: demoFirstSpaceId, memberId: 'member-2', period: '2026-12'));
    expect(said(month), "Catégorie de l'opération : prestation de services.");
  });
}
