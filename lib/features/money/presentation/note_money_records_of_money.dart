// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4766 -- money's side of the messenger's contract (NoteMoneyRecords):
// its invoices with where each stands, the member's ledger, and the two
// pages a reference opens. Wired in lib/app/feature_sheets_wiring.dart; the contract lives in core, so money imports no workspace for it.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/note_money_records.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/ui/app_snack.dart';
import '../domain/money_face.dart';
import '../providers/money_face_controller.dart';
import '../providers/money_focus_controller.dart';
import '../providers/money_providers.dart';
import '../providers/recorded_invoices.dart';
import 'invoice_actions.dart' show workspaceIsEu;
import 'invoice_status.dart';
import 'widgets/invoice_detail_sheet.dart';

/// Money's records, as the messenger reads and opens them.
class MoneyNoteRecords implements NoteMoneyRecords {
  const MoneyNoteRecords();

  @override
  Future<List<NoteInvoice>> invoices(WidgetRef ref) async {
    final invoices = await ref.read(shownInvoicesReadProvider);
    // a stored note names the true customer
    final customers = {for (final i in await ref.read(invoicesProvider.future)) i.id: i.memberName};
    final matches = await ref.read(invoiceMatchesProvider.future);
    return [
      for (final invoice in invoices)
        (
          invoice: invoice,
          customer: customers[invoice.id] ?? (throw InvoiceNotInArchive(invoice.id)),
          standing: _standingOf(invoiceLifecycleOf(invoice, matches[invoice.id], all: invoices, matches: matches)),
        ),
    ];
  }

  @override
  Future<List<LedgerEntry>> myLedger(WidgetRef ref) => ref.read(myLedgerProvider.future);

  @override
  Future<void> openInvoice(BuildContext context, WidgetRef ref, String id) async {
    final invoices = await ref.read(shownInvoicesReadProvider);
    final invoice = invoices.where((i) => i.id == id).firstOrNull;
    final matches = await ref.read(invoiceMatchesProvider.future);
    if (!context.mounted) return;
    if (invoice == null) {
      AppSnack.error(context, context.l10n.noteRefGone);
      return;
    }
    final country = ref.read(invoicingBusinessProvider).country;
    await showInvoiceDetailSheet(
      context,
      ref: ref,
      view: InvoiceDetailView(
        invoice: invoice,
        match: matches[invoice.id],
        canIssue: mayIssueInvoices(ref),
        isEu: workspaceIsEu(ref, country),
      ),
    );
  }

  @override
  void openPaymentMonth(BuildContext context, WidgetRef ref, String period) {
    // #720 -- a payment lands on the Payments face of its own month: there is
    // no per-payment page, and the month is where its conversation happens.
    ref.read(moneyFaceControllerProvider.notifier).show(MoneyFace.payments);
    ref.read(moneyFocusControllerProvider.notifier).setPeriod(period);
    context.go(Routes.money);
  }
}

/// Where an invoice in [lifecycle] stands for a reference.
NoteInvoiceStanding _standingOf(InvoiceLifecycle lifecycle) => switch (lifecycle) {
  InvoiceLifecycle.open ||
  InvoiceLifecycle.awaitingValidation ||
  InvoiceLifecycle.unverified ||
  InvoiceLifecycle.partiallyPaid => NoteInvoiceStanding.open,
  InvoiceLifecycle.paid ||
  InvoiceLifecycle.settledWithCredit ||
  InvoiceLifecycle.credited ||
  InvoiceLifecycle.takenOffInvoice ||
  InvoiceLifecycle.remainderCancelled => NoteInvoiceStanding.paid,
  InvoiceLifecycle.refunded => NoteInvoiceStanding.refunded,
  InvoiceLifecycle.erroneous => NoteInvoiceStanding.cancelled,
};
