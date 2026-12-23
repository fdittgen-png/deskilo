// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 A2 -- the credit note of a goods invoice in the reference business,
// through the app's providers on a Demo scope of its own: shared by the
// scenario checklist.
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/money/demo_standalone_invoice_commands.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/invoice_action.dart';
import 'package:deskilo/features/money/application/issue_credit_note.dart';
import 'package:deskilo/features/money/domain/credit_note_refusal.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'demo_outbox_journeys.dart' show withDemoSession;
import 'real_async.dart';

const _mugs = 'demo-item-mugs';
const _main = 'demo-place-main';

/// The owner sells three mugs on an invoice, delivers them (#4561), credits one of them: the credit
/// note cites the invoice and the line, the mug is back in the main store, the
/// same request answers the same credit note, more than is left is refused, and
/// the credited invoice is no longer marked erroneous.
Future<bool> creditNoteJourney() => withDemoSession((fixture, outbox, c) async {
  c.listen(currentWorkspaceProvider, (_, _) {});
  await c.read(currentWorkspaceProvider.future);
  final members = await c.read(workspaceMembersProvider.future);
  final customer = members.firstWhere((m) => !m.isKiosk).id;
  // the Demo seeds its archive after the space opens: wait for it, so no
  // seeding lands between the sale and the reading of its invoice
  await untilReal(
    () async =>
        (await c.read(invoiceQueriesProvider).fetchInvoices('ws-1')).isNotEmpty,
    what: 'the demo archive',
  );
  final commands = c.read(standaloneInvoiceCommandsProvider);
  final ledger =
      (commands as DemoStandaloneInvoiceCommands).goods! as DemoStockLedger;
  // #4561 -- and its goods seeds: the mugs invoice's delivery takes mugs out of the store; the ledger starts them; they land before the sale here
  await untilReal(() async {
    for (final i
        in await c.read(invoiceQueriesProvider).fetchInvoices('ws-1')) {
      if (goodsLinesOf(i.lines).any((g) => g.quantity.text == '20')) {
        return (await c
                .read(goodsDeliveryPortProvider)
                .deliveries('ws-1', GoodsDeliverySource.invoice, i.id))
            .isNotEmpty;
      }
    }
    return false;
  }, what: 'the demo goods seeds');
  final saved = await commands.saveDraft(
    workspaceId: 'ws-1',
    draft: StandaloneDraft(
      subjectMemberId: customer,
      serviceDate: fixture.seededAt,
      dueOn: fixture.seededAt.add(const Duration(days: 30)),
      lines: const [
        StandaloneLine(
          description: 'Mugs',
          quantity: '3',
          unitCode: 'piece',
          unitLabel: 'pc',
          unEceCode: 'C62',
          unitPrice: '12',
          supply: 'goods',
          itemId: _mugs,
        ),
      ],
    ),
  );
  final issued = await commands.issue(
    workspaceId: 'ws-1',
    draftId: saved.draftId,
    revision: saved.revision,
    requestId: 'scenario-credit-sale',
  );
  final invoices = c.read(invoiceQueriesProvider);
  final invoice = (await invoices.fetchInvoices('ws-1'))
      .firstWhere((i) => i.id == issued.invoiceId);
  // #4561 -- the reference business delivers its goods apart: the three mugs leave on their delivery
  await c
      .read(goodsDeliveryPortProvider)
      .deliver(
        'ws-1',
        GoodsDeliverySource.invoice,
        invoice.id,
        lines: {
          goodsLinesOf(invoice.lines).single.lineId: ExactQuantity.parse('3'),
        },
        requestId: 'scenario-credit-delivery',
      );
  final sold = ledger.balance(_mugs, _main);
  final line = creditableLines(invoice, [invoice]).single;
  final attempt = CreditNoteAttempt(
    workspaceId: 'ws-1',
    invoiceId: invoice.id,
    requestId: 'scenario-credit-note',
    lines: [(lineId: line.lineId, quantity: '1')],
  );
  final issuance = c.read(creditNoteIssuanceProvider);
  final first = await issuance.issue(attempt);
  final again = await issuance.issue(attempt);
  final over = await issuance.issue(
    CreditNoteAttempt(
      workspaceId: 'ws-1',
      invoiceId: invoice.id,
      requestId: 'scenario-credit-over',
      lines: [(lineId: line.lineId, quantity: '3')],
    ),
  );
  final all = await invoices.fetchInvoices('ws-1');
  final credit = all.firstWhere(
    (i) => i.id == (first as CommandDone<StandaloneIssued>).value.invoiceId,
  );
  final voided = await c
      .read(invoiceReceiptActionsProvider)
      .run(
        InvoiceActionAttempt(
          workspaceId: 'ws-1',
          invoiceId: invoice.id,
          kind: InvoiceActionKind.voidInvoice,
          requestId: 'scenario-credit-void',
        ),
      );
  final creditLine = credit.lines.single.commercial! as CommercialLineV1;
  return credit.creditOfInvoiceId == invoice.id &&
      credit.totalCents < 0 &&
      creditLine.creditsLineId == line.lineId &&
      creditLine.quantity.text == '1' &&
      ledger.balance(_mugs, _main).text ==
          (sold + ExactQuantity.parse('1')).text &&
      again is CommandDone<StandaloneIssued> &&
      again.value.invoiceId == credit.id &&
      again.value.replayed &&
      over is CommandRefused<StandaloneIssued> &&
      creditNoteRefusalOf(over.refusal) == CreditNoteRefusal.overLeft &&
      creditableLines(invoice, all).single.left.text == '2' &&
      voided is CommandRefused<void> &&
      (voided.refusal.details ?? '').contains('credited');
});
