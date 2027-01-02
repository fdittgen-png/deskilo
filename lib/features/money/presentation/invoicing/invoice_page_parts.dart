// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-d -- the parts of the invoice page: who and how much (the
// summary), what was invoiced (the lines), the PDF, and "More" with every
// other action of the invoice in worded sections; and the runner of the
// invoice's existing actions with the page's context.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/receivables.dart';
import '../../domain/business_link.dart';
import '../../domain/invoice_line_text.dart';
import '../../providers/bank_statement_providers.dart'
    show WorkspaceFeature, enabledFeaturesSyncProvider;
import '../../providers/money_providers.dart';
import '../invoice_actions.dart';
import '../invoice_original_document.dart';
import '../invoice_proforma.dart';
import '../invoice_status.dart';
import '../report_strings_l10n.dart';
import '../widgets/invoice_detail_sheet.dart' as sheet show InvoiceAction;
import '../widgets/linked_business_write.dart';
import '../widgets/linked_invoice_standing.dart' show linkedSendEntries;
import 'credit_notes_off_seam.dart';
import 'invoice_credit_note_sheet.dart';
import 'invoice_original_line.dart';
import 'invoice_write_off_offer.dart';
import 'invoicing_words.dart';

/// The invoice's existing actions, run with the page's context.
abstract final class InvoicePageActions {
  /// Runs [action] on [invoice] (the flows the detail sheet always had).
  static Future<void> run(
    BuildContext context,
    WidgetRef ref,
    sheet.InvoiceAction action,
    Invoice invoice,
  ) => runInvoiceAction(
    context,
    ref,
    action,
    invoice,
    countryCode: ref.read(invoicingBusinessProvider).country,
  );
}

/// Who, how much is open of the total, and the status in words.
class InvoiceSummaryCard extends StatelessWidget {
  const InvoiceSummaryCard({
    super.key,
    required this.invoice,
    required this.receivable,
    required this.today,
    this.termNote,
    this.closure,
  });

  final Invoice invoice;
  final Receivable receivable;
  final DateTime today;

  /// A quiet line under the due date: no payment term was agreed.
  final String? termNote;

  /// How a cancelled invoice ended, in place of the open amount's line.
  final Widget? closure;

  /// The quiet line under the amount: paid in full, credited whole, or what
  /// is open of which [total] and until when. Null where the status beside
  /// the amount says it all: a credit note, or payment and credit together.
  String? _under(AppLocalizations l, AppFormat format, String total) {
    final r = receivable;
    if (r.isCreditNote || r.settledWithCredit) return null;
    if (r.stage == ReceivableStage.paid) return l.invoicePagePaidInFull;
    if (r.stage == ReceivableStage.credited) return l.journeyClosedCredited;
    final due = r.dueOn;
    return due == null
        ? l.invoicePageOpenOfUndated(total)
        : l.invoicePageOpenOf(
            total,
            format.dates(DateShape.monthDay).format(due),
          );
  }

  /// What was paid of an open invoice and what a credit note took off it, each named for itself, with what is still
  /// owed; null while nothing of it is settled.
  String? _partSettled(AppLocalizations l, String Function(int minor) text) {
    final r = receivable;
    if (!r.isOutstanding || r.openMinor <= 0 || r.openMinor >= r.totalMinor) return null;
    final open = text(r.openMinor);
    return switch ((r.totalMinor - r.openMinor - r.creditedMinor, r.creditedMinor)) {
      (final paid, 0) => l.invoicePagePartPaid(text(paid), open),
      (<= 0, final credited) => l.invoicePagePartCredited(text(credited), open),
      (final paid, final credited) => l.invoicePagePartPaidAndCredited(text(paid), text(credited), open),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final format = appFormatOf(context);
    final r = receivable;
    final money = format.moneyIn(r.currency);
    final status = invoiceStatusOf(r, today);
    final total = money.formatMinor(r.totalMinor);
    return KitCard(
      key: const ValueKey('invoice-page-summary'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Text(r.customerName, style: theme.textTheme.titleSmall),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                // What is still open while it is owed; the document's total
                // once its story has ended, and of a credit note always.
                r.isOutstanding
                    ? money.formatMinor(r.openMinor)
                    : total,
                style: theme.textTheme.headlineMedium?.emphasised.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              StatusChip(
                label: statusWordsOf(l, format, r, status, today),
                tone: statusToneOf(status.kind),
                // Due today with a part paid is long: it wraps, never cut.
                whole: true,
              ),
            ],
          ),
          ?closure,
          if (closure == null)
            if (_under(l, format, total) case final under?)
              Text(
                under,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
          if (_partSettled(l, money.formatMinor) case final settled?)
            Text(settled, key: const ValueKey('invoice-page-part-settled')),
          if (termNote case final note?)
            Text(
              note,
              key: const ValueKey('invoice-page-term-note'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// What was invoiced, line by line, in the words the PDF uses.
class InvoiceLinesCard extends StatelessWidget {
  const InvoiceLinesCard({super.key, required this.invoice});

  final Invoice invoice;

  /// Says that the amounts shown include the tax, in the word of the invoice's
  /// own tax; null when no line shows more than its price before tax.
  String? _taxInside(AppLocalizations l) {
    final inside = invoice.lines.any(
      (line) => line.amountCents != (line.netCents ?? line.authoritativeNetCents),
    );
    if (!inside) return null;
    // Only a sales-tax document keeps the price before tax on its lines.
    return invoice.lines.any((line) => line.netCents != null)
        ? l.invoicePageAmountsWithSalesTax
        : l.invoicePageAmountsWithVat;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final format = appFormatOf(context);
    final words = reportStringsFor(context);
    final money = format.moneyIn(invoice.currency);
    return KitCard(
      key: const ValueKey('invoice-page-lines'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          KitLabel(l.invoicePageInvoiced),
          if (_taxInside(l) case final words?)
            Text(
              words,
              key: const ValueKey('invoice-page-tax-inside'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          for (final line in invoice.lines)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [
                Expanded(
                  child: Text(
                    invoiceLineText(words, line, period: invoice.period),
                  ),
                ),
                Text(
                  money.formatMinor(line.amountCents),
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The document as the customer received it.
class InvoicePdfCard extends ConsumerWidget {
  const InvoicePdfCard({super.key, required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return KitCard(
      key: const ValueKey('invoice-page-pdf'),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          Icon(Icons.description_outlined, color: theme.colorScheme.primary),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.invoicePagePdf, style: theme.textTheme.titleSmall),
                Text(
                  l.invoicePagePdfHint,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
                if (invoice.keepsOriginal) InvoiceOriginalLine(invoice: invoice),
              ],
            ),
          ),
          TextButton(
            key: const ValueKey('invoice-page-view'),
            onPressed: () => InvoicePageActions.run(
              context,
              ref,
              sheet.InvoiceAction.quickView,
              invoice,
            ),
            child: Text(l.invoicePageView),
          ),
        ],
      ),
    );
  }
}

/// The proforma asks for the whole total: only while nothing is paid and no
/// payment is on its way.
bool _proformaOffered(Receivable? r) =>
    r != null && r.stage == ReceivableStage.open && !r.paymentPending;

/// One line of the More menu: its key, its words, and what it does (a header
/// has no action).
typedef _Entry = (String, String?, VoidCallback?);

/// Every other action of the invoice, in worded sections: the document,
/// the reminders, the corrections (section 4 of the final design).
class InvoiceMoreMenu extends ConsumerWidget {
  const InvoiceMoreMenu({
    super.key,
    required this.invoice,
    required this.receivable,
    this.awaitsReplacement = false,
  });

  final Invoice invoice;
  final Receivable? receivable;

  /// Cancelled as issued by mistake and not replaced yet: the replacement
  /// can still be issued.
  final bool awaitsReplacement;

  VoidCallback _run(
    BuildContext context,
    WidgetRef ref,
    sheet.InvoiceAction action,
  ) =>
      () => InvoicePageActions.run(context, ref, action, invoice);

  /// The document: see it, download it, share it, its e-invoice, a proforma.
  List<_Entry> _document(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final r = receivable;
    // 2014/55/EU: the e-invoice is for EU businesses, answered from the
    // live context alone (no answer while it is not ready).
    final eu = watchWorkspaceIsEu(
      ref,
      ref.watch(invoicingBusinessProvider).country,
    );
    return [
      ('invoice-more-document', l.invoicePageMoreDocument, null),
      (
        'invoice-more-view',
        l.invoicePageMoreQuickView,
        _run(context, ref, sheet.InvoiceAction.quickView),
      ),
      (
        'invoice-more-download',
        l.invoicePageMoreDownload,
        _run(context, ref, sheet.InvoiceAction.downloadPdf),
      ),
      (
        'invoice-more-share',
        l.invoicePageMoreShare,
        _run(context, ref, sheet.InvoiceAction.sharePdf),
      ),
      // #3853 — today's copy with the payment status, never the original.
      if (invoice.keepsOriginal)
        (
          'invoice-more-copy-payment-status',
          l.invoiceCopyWithPaymentStatus,
          () => InvoiceDocumentFlow(context, ref).copyWithPaymentStatus(invoice),
        ),
      if (eu)
        (
          'invoice-more-einvoice',
          l.invoicePageMoreEInvoice,
          _run(context, ref, sheet.InvoiceAction.eInvoice),
        ),
      // An issued invoice re-sent as a payment request; the document does
      // not change.
      if (_proformaOffered(r))
        (
          'invoice-more-proforma',
          l.invoiceProformaAction,
          () => shareProforma(context, ref, invoice),
        ),
      ...linkedSendEntries(context, ref, invoice),
    ];
  }

  /// The reminders: share one (whatever the reminder mode) and hold them.
  List<_Entry> _reminders(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final r = receivable;
    if (!(r?.isOutstanding ?? false)) return const [];
    return [
      ('invoice-more-reminders', l.invoicePageMoreReminders, null),
      // the server holds the reminder while a payment waits, and the page's line says so
      if (invoice.totalCents > 0 && !waitingPaymentHolds(ref, invoice))
        (
          'invoice-more-remind',
          l.invoicePageMoreRemind,
          _run(context, ref, sheet.InvoiceAction.remind),
        ),
      (
        'invoice-more-hold',
        r!.onHold ? l.invoicePageMoreRelease : l.invoicePageMoreHold,
        _run(context, ref, sheet.InvoiceAction.dunningHold),
      ),
    ];
  }

  /// The payment: match one to this invoice (a credit note is never matched).
  List<_Entry> _payment(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    if (!(receivable?.isOutstanding ?? false) || invoice.totalCents <= 0) {
      return const [];
    }
    return [
      ('invoice-more-payment', l.invoicePageMorePayment, null),
      (
        'invoice-more-match',
        l.invoicePageMoreMatch,
        _run(context, ref, sheet.InvoiceAction.markPaid),
      ),
    ];
  }

  /// The corrections THIS invoice still accepts: its own match decides, not
  /// the customer's other payments. Replace or cancel an open one nothing is
  /// matched to; write off what a part payment left, once.
  List<_Entry> _corrections(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final r = receivable;
    final matches = ref.watch(invoiceMatchesProvider).value;
    final match = matches?[invoice.id];
    final all = ref.watch(shownInvoicesProvider).value;
    final open =
        r != null &&
        r.stage == ReceivableStage.open &&
        match == null &&
        invoiceLifecycleOf(invoice, match, all: all ?? const [], matches: matches ?? const {}) ==
            InvoiceLifecycle.open;
    final partly = r?.stage == ReceivableStage.partlyPaid;
    // #4558 -- a credit note corrects an issued standalone invoice while a line has something left; an invoice its
    // credit notes correct is never also cancelled. Until the invoices are read no credit note is offered on a guess,
    // and Cancel stays as before: the server refuses a credited invoice in words.
    final credit = all != null && creditableLines(invoice, all).isNotEmpty;
    final creditOn = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.invoiceCreditNotes);
    final cancel = open && (all == null || creditNotesOf(invoice, all).isEmpty);
    if (!(open || partly || awaitsReplacement || credit)) return const [];
    return [
      ('invoice-more-corrections', l.invoicePageMoreCorrections, null),
      if (awaitsReplacement)
        (
          'invoice-more-issue-replacement',
          l.invoicePageMoreIssueReplacement,
          _run(context, ref, sheet.InvoiceAction.replace),
        ),
      if (credit)
        (
          'invoice-more-credit-note',
          creditOn ? l.invoiceCreditNoteAction : l.creditOffEntry,
          () => _creditNote(context, ref, all, on: creditOn),
        ),
      if (cancel) ...[
        (
          'invoice-more-replace',
          l.invoicePageMoreReplace,
          _run(context, ref, sheet.InvoiceAction.replace),
        ),
        (
          'invoice-more-cancel',
          l.invoicePageMoreCancel,
          _run(context, ref, sheet.InvoiceAction.markErroneous),
        ),
      ],
      ...writeOffEntries(context, ref, invoice, r),
    ];
  }

  /// Opens the credit note against [all]; while credit notes are not [on],
  /// after they were switched on right here.
  Future<void> _creditNote(
    BuildContext context,
    WidgetRef ref,
    Iterable<Invoice> all, {
    required bool on,
  }) async {
    if (!on && !(await ref.read(creditNotesSwitchOnProvider)?.call(context, ref) ?? false)) return;
    if (!context.mounted) return;
    await InvoiceCreditNoteSheet(context, invoice, all).show();
  }

  /// The entries in their worded sections; a header has no action.
  List<_Entry> _entries(BuildContext context, WidgetRef ref) => [
    ..._document(context, ref),
    ..._reminders(context, ref),
    ..._payment(context, ref),
    ..._corrections(context, ref),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = _entries(context, ref);
    final about = context.l10n.invoicePageTitle(invoice.number);
    // #4795 -- the page's other actions are the kit's worded More, its sections headed by the lines without an action
    return PageMoreMenu(
      key: const ValueKey('invoice-page-more'),
      entries: [
        for (final e in entries)
          if (e.$3 case final run?)
            PageMoreEntry(key: ValueKey(e.$1), label: e.$2 ?? '', onSelected: run)
          else
            PageMoreEntry.heading(key: ValueKey(e.$1), label: e.$2 ?? ''),
        ...linkedWriteEntries(context, ref, (
          workspaceId: invoice.workspaceId,
          kind: NewLinkedRecordKind.customer,
          recordId: invoice.memberId,
        ), about),
      ],
    );
  }
}
