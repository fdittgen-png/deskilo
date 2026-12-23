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

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/shortcuts/app_shortcuts.dart';
import '../../../../core/shortcuts/shortcut_scope.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_dialog.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/bar_title.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/record_pane_bar.dart';
import '../../../../core/ui/kit/story.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/scoped_messenger.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/invoice_detail_facts.dart';
import '../../application/receivables.dart';
import '../../domain/invoice_due.dart';
import '../../providers/money_providers.dart';
import '../dunning_hold_actions.dart';
import '../invoice_email_actions.dart';
import '../invoice_status.dart';
import '../widgets/invoice_detail_sheet.dart' as sheet show InvoiceAction;
import '../widgets/invoice_detail_sheet.dart' show InvoiceApprovals;
import '../widgets/reminder_evidence_list.dart';
import 'invoice_credit_story.dart';
import 'invoice_details_section.dart';
import 'invoice_order_payment.dart';
import 'invoice_page_bar.dart';
import 'invoice_page_parts.dart';
import 'invoicing_reads.dart';
import 'withdrawal_notices_card.dart';

/// What the story needs beyond the receivable: the hold's reason, and the
/// day a cancelled invoice was cancelled with the number that replaced it.
typedef _StoryFacts = ({
  String? heldReason,
  DateTime? cancelledOn,
  String? replacedBy,
});

/// Opens [invoiceId]'s page over the current one, full screen; the app
/// opens an invoice at its address (#3607, #3614).
@visibleForTesting
Future<void> openInvoicePage(BuildContext context, String invoiceId) =>
    showAppDialog<void>(
      context: context,
      // Its own messenger: what an action says is said once, on the page,
      // not also on the home under it.
      builder: (_) => AppDialog.fullscreen(
        child: ScopedMessenger(child: InvoicePage(invoiceId: invoiceId)),
      ),
    );

/// #4094 -- the bar's title: the words and the number, or the number alone
/// when the bar has not the width for both.
BarTitle _numberTitle(AppLocalizations l, Invoice invoice) =>
    BarTitle(l.invoicePageTitle(invoice.number), whenCut: invoice.number);

class InvoicePage extends ConsumerWidget {
  const InvoicePage({super.key, required this.invoiceId, this.onClose});

  final String invoiceId;

  /// Set when the page is a panel beside the list: its close button.
  final VoidCallback? onClose;

  /// Whether the list of invoices has its last word. An invoice issued a moment ago is not in the list from before: while
  /// that is read again, a missing invoice is not yet an unreadable one.
  // #4414 kept: an invoice no longer readable says so on its page
  static bool _hasAnswered(AsyncValue<List<Invoice>> read) => read.hasError || read.hasValue && !read.isLoading;

  /// The page before its invoice is read, or once it cannot be: a way out.
  Widget _waiting(BuildContext context, {required bool unreadable}) => Scaffold(
    key: ValueKey('invoice-page-$invoiceId'),
    // no invoice to name yet: the place, and the page's own close
    appBar: pageBar(
      context,
      title: context.l10n.featureInvoicing,
      actions: [_closeButton(context)],
      impliesBack: false,
    ),
    body: unreadable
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final read = ref.watch(shownInvoicesProvider);
    final invoices = read.value;
    final invoice = invoices?.where((i) => i.id == invoiceId).firstOrNull;
    // #3680 — the status is stated once the match is read (a failed read is
    // a named source that withholds actions).
    final matchRead = ref.watch(invoiceMatchesProvider);
    // #4414 kept: waiting, or unreadable: the page keeps a way out
    if (invoice == null || !matchRead.hasValue && !matchRead.hasError) {
      // Still loading, or no longer readable: either way the page keeps a
      // way out.
      return _waiting(
        context,
        unreadable: invoice == null && _hasAnswered(read),
      );
    }
    // #3607 — read among every invoice, so a regrouped source names the
    // settlement it went into (its number is another invoice's); then this
    // invoice's own receivable.
    final all = ref.watch(invoicingReaderProvider).read(invoices ?? [invoice]);
    final receivables = [
      for (final r in all)
        if (r.invoiceId == invoice.id) r,
    ];
    final matches = matchRead.value ?? const <String, InvoiceMatch>{}; // empty-ok: a failed read is a named source; the page offers no action then
    final match = matches[invoice.id];
    final documents = invoices ?? [invoice];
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
      body: ListView(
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
                  _story(context, ref, r, today, (
                    heldReason: heldReason,
                    cancelledOn: lifecycle == InvoiceLifecycle.erroneous
                        ? invoice.voidedAt
                        : null,
                    replacedBy: replacement?.number,
                  )),
                  ..._creditStory(context, ref, invoice, documents, matchRead.value),
                  // The reminders sent and their evidence, and who released
                  // the payment: collapsed, so the page stays calm.
                  if (r.remindersSent > 0)
                    _folded(
                      'invoice-page-reminders',
                      l.invoicePageReminders(r.remindersSent),
                      ReminderEvidenceList(invoiceId: invoice.id),
                    ),
                  // #3673 — the invoice by e-mail: what the server recorded.
                  InvoiceEmailPanel(invoice: invoice),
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
          // the invoice of an order takes a payment by the method the order agreed
          if (r != null) InvoiceOrderPayment(invoice: invoice),
          InvoiceLinesCard(invoice: invoice),
          const SizedBox(height: AppSpacing.md),
          InvoicePdfCard(invoice: invoice),
        ],
      ),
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
        (invoice.totalCents < 0 || liveCreditNotesOf(invoice, documents).isNotEmpty))
      InvoiceCreditStory(
        key: const ValueKey('invoice-page-credit-story'),
        invoice: invoice,
        all: documents,
        matches: matches,
        dayOf: ref.watch(invoicingBusinessProvider).dayOf,
        onOpen: (id) => openInvoicePage(context, id),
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
          onTap: () => openInvoicePage(context, replacement.id),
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

  Widget _story(
    BuildContext context,
    WidgetRef ref,
    Receivable r,
    DateTime today,
    _StoryFacts facts,
  ) {
    final (:heldReason, :cancelledOn, :replacedBy) = facts;
    final l = context.l10n;
    final format = appFormatOf(context);
    String day(DateTime? d) =>
        d == null ? '' : format.dates(DateShape.monthDay).format(d);
    final reminder = ref.watch(invoiceRemindersProvider).value?[r.invoiceId];
    final late = r.isLateOn(today);
    final lines = <StoryLine>[
      (text: l.invoicePageStoryIssued, when: day(r.issuedOn)),
      if (late && r.dueOn != null)
        (text: l.invoicePageStoryDue, when: day(r.dueOn)),
      for (var k = 1; k <= r.remindersSent; k++)
        (
          text: l.invoicePageStoryReminder(k),
          // The last reminder's day is recorded; the earlier ones are counted.
          when: k == r.remindersSent ? day(reminder?.last) : '',
        ),
      if (r.paymentDeclared)
        (
          text: l.invoicePageStoryDeclared(r.customerName),
          when: day(r.declaredOn),
        ),
      if (r.paidOn != null) (text: l.invoicePageStoryPaid, when: day(r.paidOn)),
      // A cancellation ends the story, dated, saying how it ended.
      if (cancelledOn != null)
        (
          text: replacedBy == null
              ? l.invoicePageCancelledNotReplaced
              : l.invoicePageCancelledReplaced(replacedBy),
          when: day(cancelledOn),
        ),
    ];
    final now = _nowOf(l, format, r, today, heldReason);
    return Story(
      lines: lines,
      now: now == null ? null : (text: now, when: l.invoicePageToday),
    );
  }

  /// What is awaited today, or null when the story has ended.
  static String? _nowOf(
    AppLocalizations l,
    AppFormat format,
    Receivable r,
    DateTime today,
    String? heldReason,
  ) {
    if (r.stage == ReceivableStage.refundOwed) {
      return r.awaitingSecondApproval
          ? l.invoicePageNowApproval
          : l.invoicePageNowRefund;
    }
    if (!r.isOutstanding) return null;
    if (r.eInvoiceRejected) return l.invoicePageNowRejected;
    if (r.paymentDeclared) return l.invoicePageNowDeclared;
    if (r.awaitingSecondApproval) return l.invoicePageNowApproval;
    if (r.paymentToMatch) return l.invoicePageNowToMatch;
    if (r.awaitingCustomerConfirmation) return l.invoicePageNowCustomer;
    if (r.onHold) {
      // On hold, and why: the reason the issuer gave.
      return heldReason == null
          ? l.invoicePageNowHold
          : l.invoiceHeldNote(dunningHoldReasonLabel(l, heldReason));
    }
    if (r.isLateOn(today)) {
      if (r.remindersExhausted) {
        // Write-off is named only where More offers it.
        return invoiceWriteOffOffered(r)
            ? l.invoicePageNowEveryReminder
            : l.invoicePageNowEveryReminderNoWriteOff;
      }
      if (r.reminderDueLevel case final level?) {
        return l.invoicePageNowReminder(level);
      }
      return l.invoicePageNowWaiting;
    }
    final due = r.dueOn;
    return due == null
        ? l.invoicePageNowWaiting
        : dueStateOn(due, today) == DueState.dueToday
        ? l.invoicingStatusDueToday
        : l.invoicePageNowDue(format.dates(DateShape.monthDay).format(due));
  }
}
