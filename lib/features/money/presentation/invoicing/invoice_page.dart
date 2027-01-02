// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-d -- one invoice: who, how much is open of the total, its status
// in words, what happened (dated, the last line "now"), what was invoiced,
// the PDF, and "More" with every action the invoice had before (section 4
// of the final design). The main action sits in a bottom bar under the
// thumb: Share reminder n (by hand), Confirm / Not received (a declared
// payment), Match the payment, Pay back (a credit note) or the
// e-invoice to fix. A phone opens it as a page; a desk keeps it beside
// the list ([panel]).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/shortcuts/app_shortcuts.dart';
import '../../../../core/shortcuts/shortcut_scope.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/bar_title.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/record_pane_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/invoice_detail_facts.dart';
import '../../application/receivables.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart' show mayIssueInvoicesProvider;
import '../invoice_email_actions.dart';
import '../invoice_goods_delivery.dart';
import '../invoice_status.dart';
import '../widgets/goods_proofs_card.dart';
import '../widgets/invoice_detail_sheet.dart' as sheet show InvoiceAction;
import '../widgets/invoice_detail_sheet.dart' show InvoiceApprovals;
import '../widgets/linked_invoice_standing.dart';
import '../widgets/payment_left_open_notice.dart';
import '../widgets/reminder_evidence_list.dart';
import 'invoice_credit_story.dart';
import 'invoice_details_section.dart';
import 'invoice_home_vat_lines.dart';
import 'invoice_page_bar.dart';
import 'invoice_page_parts.dart';
import 'invoice_story.dart';
import 'invoicing_reads.dart';
import 'withdrawal_notices_card.dart';

/// #4094 -- the bar's title: the words and the number, or the number alone
/// when the bar has not the width for both. A credit note is called one.
BarTitle _numberTitle(AppLocalizations l, Invoice invoice) => BarTitle(
  invoice.isCreditNote ? l.creditNotePageTitle(invoice.number) : l.invoicePageTitle(invoice.number),
  whenCut: invoice.number,
);

class InvoicePage extends ConsumerWidget {
  const InvoicePage({super.key, required this.invoiceId, this.onClose});

  final String invoiceId;

  /// Set when the page is a panel beside the list: its close button.
  final VoidCallback? onClose;

  /// Whether [read] has its last word: a missing invoice is not yet an unreadable one while the server is asked again.
  // #4414 kept: an invoice no longer readable says so on its page
  static bool _hasAnswered(AsyncValue<Object?> read) => read.hasValue && !read.isLoading;

  /// The invoice of this page: from the list ([read]), else asked for alone once the list has answered without it or
  /// not at all. Without one, the server says that it cannot be read (unreadable) or did not answer (failure).
  ({Invoice? invoice, bool listed, bool unreadable, Object? failure}) _find(WidgetRef ref, AsyncValue<List<Invoice>> read) {
    final listed = read.value?.where((i) => i.id == invoiceId).firstOrNull;
    // #4414 kept: a list that failed is not the last word on this invoice
    final asksAlone = listed == null && (read.hasValue || read.hasError);
    if (!asksAlone) return (invoice: listed, listed: listed != null, unreadable: false, failure: null);
    final alone = ref.watch(shownInvoiceByIdProvider(invoiceId));
    final missing = alone.value == null;
    return (
      invoice: alone.value,
      listed: false,
      unreadable: missing && _hasAnswered(alone) && !read.isLoading,
      failure: missing && !alone.isLoading ? alone.error : null,
    );
  }

  /// The page before its invoice is read, once it cannot be, or when reading it alone failed ([failure], which
  /// [onRetry] reads again): a way out in every case.
  Widget _waiting(BuildContext context, {required bool unreadable, Object? failure, required VoidCallback onRetry}) => Scaffold(
    key: ValueKey('invoice-page-$invoiceId'),
    // no invoice to name yet: the place, and the page's own close
    appBar: pageBar(
      context,
      title: context.l10n.featureInvoicing,
      actions: [_closeButton(context)],
      impliesBack: false,
    ),
    body: failure != null
        ? ListView(padding: AppSpacing.mdAll, children: [ReadFailureBanner(error: failure, onRetry: onRetry)])
        : unreadable
        ? Center(
            child: Padding(
              padding: AppSpacing.mdAll,
              child: Text(
                context.l10n.invoicePageUnreadable,
                key: const ValueKey('invoice-page-unreadable'),
                textAlign: TextAlign.center,
              ),
            ),
          )
        : const LoadingView(),
  );

  /// #3610 — Ctrl/⌘+P: the page's document, as its card opens it.
  Map<AppShortcutId, VoidCallback> _keys(
    BuildContext context,
    WidgetRef ref,
    Invoice invoice,
  ) => {
    AppShortcutId.print: () => InvoicePageActions.run(
      context,
      ref,
      sheet.InvoiceAction.quickView,
      invoice,
    ),
  };

  /// What was invoiced, and for goods what became of them: when and how they are delivered, what is left to deliver, and
  /// the proofs that they left the country.
  List<Widget> _linesAndGoods(WidgetRef ref, Invoice invoice) => [
    InvoiceLinesCard(invoice: invoice),
    InvoiceDeliveryTermLine(invoice: invoice),
    InvoiceHomeVatLines(invoice: invoice),
    InvoiceGoodsDelivery(invoice: invoice, mayIssue: ref.watch(mayIssueInvoicesProvider), asCard: true),
    GoodsProofsCard(invoice: invoice),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final read = ref.watch(shownInvoicesProvider);
    final invoices = read.value;
    final found = _find(ref, read);
    final invoice = found.invoice;
    // #3680 — the status is stated once the match is read (a failed read is
    // a named source that withholds actions).
    final matchRead = ref.watch(invoiceMatchesProvider);
    // #4414 kept: waiting, or unreadable: the page keeps a way out
    if (invoice == null || !matchRead.hasValue && !matchRead.hasError) {
      // Still loading, or no longer readable: either way the page keeps a
      // way out.
      return _waiting(
        context,
        unreadable: found.unreadable,
        failure: found.failure,
        onRetry: () => ref.invalidate(invoiceByIdProvider(invoiceId)),
      );
    }
    // #3607 — read among every invoice, so a regrouped source names the
    // settlement it went into (its number is another invoice's); then this
    // invoice's own receivable.
    final documents = [if (!found.listed) invoice, ...?invoices];
    final all = ref.watch(invoicingReaderProvider).read(documents);
    final receivables = [
      for (final r in all)
        if (r.invoiceId == invoice.id) r,
    ];
    final matches = matchRead.value ?? const <String, InvoiceMatch>{}; // empty-ok: a failed read is a named source; the page offers no action then
    final match = matches[invoice.id];
    final lifecycle = invoiceLifecycleOf(invoice, match, all: documents, matches: matches);
    final replacement = invoices
        ?.where((i) => i.replacesInvoiceId == invoice.id)
        .firstOrNull;
    final heldReason = ref.watch(dunningHoldsProvider).value?[invoice.id];
    final facts = InvoiceDetailFacts.of(
      invoice,
      match,
      canIssue: true,
      showMemberName: false,
    );
    final r = receivables.isEmpty ? null : receivables.first;
    // The business's calendar day, from the workspace's own context.
    final today = ref
        .watch(invoicingBusinessProvider)
        .dayOf(ref.watch(clockProvider).now());
    // #3742 — the page is built from the receivables, which wait for the
    // rules; a rules read that fails is named on the home with Try again.
    final rules = ref.watch(dunningRulesProvider).value;
    if (rules == null) return readsStandIn(ref, [dunningRulesProvider])!;
    final mode = rules.automatic ? ReminderMode.automatic : ReminderMode.byHand;
    final menu = InvoiceMoreMenu(
      invoice: invoice,
      receivable: r,
      awaitsReplacement:
          lifecycle == InvoiceLifecycle.erroneous && replacement == null,
    );
    return ShortcutScope(
      handlers: _keys(context, ref, invoice),
      child: Scaffold(
      key: ValueKey('invoice-page-$invoiceId'),
      appBar: _bar(context, invoice, menu),
      // While a source the bar reads has failed, the bar would offer an
      // action on a guess: it stays away until the source reads again.
      bottomNavigationBar: r == null || _barSourceFailed(ref)
          ? null
          : InvoicePageBar(
              invoice: invoice,
              receivable: r,
              today: today,
              mode: mode,
            ),
      // Tab walks the whole page before the bar below it, also the part that is still to be scrolled to.
      body: FocusTraversalGroup(child: ListView(
        padding: AppSpacing.mdAll,
        children: [
          if (r != null) ...[
            InvoiceSummaryCard(
              invoice: invoice,
              receivable: r,
              today: today,
              termNote: facts.showMaturityReview
                  ? l.invoiceMaturityReview
                  : null,
              closure: _closureOf(context, invoice, match, lifecycle, replacement),
            ),
            const SizedBox(height: AppSpacing.md),
            KitCard(
              key: const ValueKey('invoice-page-story'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.sm,
                children: [
                  KitLabel(l.invoicePageWhatHappened),
                  InvoiceStory(
                    invoice: invoice,
                    receivable: r,
                    today: today,
                    heldReason: heldReason,
                    cancelledAt: lifecycle == InvoiceLifecycle.erroneous
                        ? invoice.voidedAt
                        : null,
                    replacedBy: replacement?.number,
                  ),
                  // The invoice by e-mail, right under what the story says of
                  // it: "not sent yet" stands beside the way to send it.
                  InvoiceEmailPanel(invoice: invoice),
                  PaymentLeftOpenNotice(invoice: invoice),
                  LinkedInvoiceStanding(invoice: invoice),
                  ..._creditStory(context, ref, invoice, documents, matchRead.value),
                  // The reminders sent and their evidence, and who released
                  // the payment: collapsed, so the page stays calm.
                  if (r.remindersSent > 0)
                    _folded(
                      'invoice-page-reminders',
                      l.invoicePageReminders(r.remindersSent),
                      ReminderEvidenceList(invoiceId: invoice.id),
                    ),
                  if (match?.eventId case final eventId?)
                    _folded(
                      'invoice-page-approvals',
                      l.invoicePageApprovals,
                      InvoiceApprovals(eventId: eventId),
                    ),
                  // What the old sheet showed: who issued it, billed to,
                  // the amounts, the settlement trail, the transmission.
                  InvoiceDetailsSection(
                    invoice: invoice,
                    replacedByNumber: replacement?.number ?? '',
                  ),
                  // the withdrawal notice for the pass this invoice sold, for whoever reads the customers' invoices
                  WithdrawalNoticesCard(workspaceId: invoice.workspaceId, invoiceId: invoice.id),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          ..._linesAndGoods(ref, invoice),
          const SizedBox(height: AppSpacing.md),
          InvoicePdfCard(invoice: invoice),
        ],
      )),
    ),
    );
  }

  /// The other document of a credit, its reason and its refund; nothing on an
  /// invoice no credit note was issued for, nor while the payments ([matches])
  /// are unread: what is to be paid back is not known then.
  List<Widget> _creditStory(
    BuildContext context,
    WidgetRef ref,
    Invoice invoice,
    List<Invoice> documents,
    Map<String, InvoiceMatch>? matches,
  ) => [
    if (matches != null &&
        (invoice.isCreditNote || liveCreditNotesOf(invoice, documents).isNotEmpty))
      InvoiceCreditStory(
        key: const ValueKey('invoice-page-credit-story'),
        invoice: invoice,
        all: documents,
        matches: matches,
        dayOf: ref.watch(invoicingBusinessProvider).dayOf,
        onOpen: (id) => openRecordOver(context, Routes.invoice(id)),
      ),
  ];

  /// A part of the story that opens on demand under [title].
  static Widget _folded(String key, String title, Widget child) => Material(
    // Its tile paints on the card, not under it.
    type: MaterialType.transparency,
    child: ExpansionTile(
      key: ValueKey(key),
      tilePadding: EdgeInsets.zero,
      title: Text(title),
      children: [child],
    ),
  );

  /// The invoice's bar: its header and close beside the invoices, or the bar of a page of its own.
  PreferredSizeWidget _bar(BuildContext context, Invoice invoice, Widget menu) {
    final title = _numberTitle(context.l10n, invoice);
    return switch (onClose) {
      final close? => titledRecordPaneBar(
        context,
        title: title,
        onClose: close,
        closeKey: const ValueKey('invoice-page-close'),
        actions: [menu],
      ),
      null => titledPageBar(context, title: title, actions: [menu]),
    };
  }

  /// Closes the page: the panel's own close beside the list, else the
  /// dialog or route the page was opened in.
  Widget _closeButton(BuildContext context) => IconButton(
    key: const ValueKey('invoice-page-close'),
    tooltip: context.l10n.invoicePageClose,
    onPressed: onClose ?? () => Navigator.of(context).maybePop(),
    icon: const Icon(Icons.close),
  );

  /// Whether a source the bottom bar decides from has failed: the
  /// invoices, matches, reminders, holds or e-invoice transmissions.
  static bool _barSourceFailed(WidgetRef ref) =>
      ref.watch(invoicingFailedSourcesProvider).isNotEmpty;

  /// How a cancelled invoice ended, never a bare "Cancelled": replaced by
  /// another (which opens it), not replaced yet, or its remainder written
  /// off. Null while the invoice has not ended that way.
  Widget? _closureOf(
    BuildContext context,
    Invoice invoice,
    InvoiceMatch? match,
    InvoiceLifecycle lifecycle,
    Invoice? replacement,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final quiet = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    switch (lifecycle) {
      case InvoiceLifecycle.erroneous:
        if (replacement == null) {
          return Text(l.invoicePageCancelledNotReplaced, style: quiet);
        }
        return InkWell(
          key: const ValueKey('invoice-page-replaced-by'),
          onTap: () => openRecordOver(context, Routes.invoice(replacement.id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Text(
              l.invoicePageCancelledReplaced(replacement.number),
              style: TextStyle(color: theme.colorScheme.primary),
            ),
          ),
        );
      case InvoiceLifecycle.remainderCancelled:
        final rest = invoice.totalCents - (match?.paidCents ?? 0);
        return Text(
          l.invoicePageRemainderWrittenOff(
            appFormatOf(context).moneyIn(invoice.currency).formatMinor(rest),
          ),
          style: quiet,
        );
      case _:
        return null;
    }
  }
}
