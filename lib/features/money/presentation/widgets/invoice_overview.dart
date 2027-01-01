// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../domain/dunning.dart';
import '../../domain/invoice_due.dart';
import '../../domain/money_face.dart';
import '../../providers/money_face_controller.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart' show joinedRecordsProvider;
import '../invoice_status.dart';
import 'invoice_journey_view.dart';
import 'invoice_process_sheet.dart';

/// #726 — what a member owes across their invoices, judged by the
/// workspace's own payment term (the dunning rules' first delay): open
/// invoices, the sum still due, and how many are past the term.
class InvoiceExposure {
  const InvoiceExposure({
    required this.open,
    required this.overdue,
    required this.dueCents,
    this.overdueCents = 0,
    this.unverified = const [],
    required this.currency,
    required this.termDays,
  });

  final List<Invoice> open;
  final List<Invoice> overdue;
  final int dueCents;

  /// #4854 — what the overdue invoices still owe, by [invoiceBalanceOf].
  final int overdueCents;

  /// #4959 -- invoices whose payment was matched under a resolution this app does not know: not in [dueCents] (what
  /// they still owe is unknown), and said beside it.
  final List<Invoice> unverified;
  final String currency;
  final int termDays;

  bool get isEmpty => open.isEmpty && unverified.isEmpty;

  /// Days until (positive) or past (negative) the term of [invoice], on
  /// [today]: the present day of the business, as the invoice has its day.
  int daysToTerm(Invoice invoice, DateTime today) => invoiceDue(
    dueOn: invoice.dueOn,
    issuedAt: invoice.issuedAt,
    termDays: termDays,
    now: today,
  ).daysToTerm;

  static InvoiceExposure of({
    required Iterable<Invoice> invoices,
    required Map<String, InvoiceMatch> matches,
    required DunningRules rules,
    required DateTime now,
    required String fallbackCurrency,
  }) {
    final open = <Invoice>[];
    final unverified = <Invoice>[];
    int owed(Invoice i) =>
        invoiceBalanceOf(i, matches[i.id], all: invoices, matches: matches).remainingCents;
    for (final i in invoices) {
      if (i.totalCents <= 0) continue;
      // #831 — a settled source is owed through its settlement, once.
      if (i.isFolded) continue;
      // #4892 — a partly paid invoice is still open for its remainder; one
      // its credit notes settled owes nothing and is not.
      final lifecycle = invoiceLifecycleOf(i, matches[i.id], all: invoices, matches: matches);
      if (lifecycle == InvoiceLifecycle.unverified) {
        unverified.add(i);
        continue;
      }
      if (lifecycle != InvoiceLifecycle.open &&
          lifecycle != InvoiceLifecycle.partiallyPaid) {
        continue;
      }
      if (owed(i) <= 0) continue;
      open.add(i);
    }
    open.sort((a, b) => a.issuedAt.compareTo(b.issuedAt));
    final overdue = [
      for (final i in open)
        // #3285 — the one due rule: the frozen date wins, the due day is not late.
        if (invoiceDue(
          dueOn: i.dueOn,
          issuedAt: i.issuedAt,
          termDays: rules.firstAfterDays,
          now: now,
        ).overdue)
          i,
    ];
    return InvoiceExposure(
      open: open,
      overdue: overdue,
      dueCents: open.fold(0, (sum, i) => sum + owed(i)),
      overdueCents: overdue.fold(0, (sum, i) => sum + owed(i)),
      unverified: unverified,
      currency: open.isEmpty ? fallbackCurrency : open.first.currency,
      termDays: rules.firstAfterDays,
    );
  }
}

/// The member's exposure from the providers, or null while loading.
InvoiceExposure? watchExposure(WidgetRef ref, String memberId, String currency) {
  final invoices = ref.watch(shownInvoicesProvider).value;
  // #3680 — nor while the matches are not read: an unread match is not
  // "overdue".
  final matches = ref.watch(invoiceMatchesProvider).value;
  // #3742 — nor before the business's own reminder rules.
  final rules = ref.watch(dunningRulesProvider).value;
  // Nor before the joined records: the exposure is over all of a person's.
  final records = ref.watch(joinedRecordsProvider).value?.recordsOf(memberId);
  if (invoices == null || matches == null || rules == null || records == null) return null;
  return InvoiceExposure.of(
    invoices: invoices.where((i) => records.contains(i.memberId)),
    matches: matches,
    rules: rules,
    now: ref.watch(invoicingBusinessProvider).dayOf(ref.watch(clockProvider).now()),
    fallbackCurrency: currency,
  );
}

/// The red strip above the Payments and Invoices faces while something
/// is past the term: how many, how much, and the way to settle it.
class OverdueBanner extends ConsumerWidget {
  const OverdueBanner({super.key, required this.exposure});

  final InvoiceExposure exposure;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (exposure.overdue.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final amount = appFormatOf(context).moneyIn(exposure.currency).formatMinor(
      exposure.overdueCents,
    );
    return Card(
      key: const ValueKey('money-overdue-banner'),
      color: scheme.errorContainer,
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Row(children: [
          Icon(Icons.notification_important_outlined,
              color: scheme.onErrorContainer),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              l10n.moneyOverdueBanner(exposure.overdue.length, amount),
              style: TextStyle(
                color: scheme.onErrorContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            key: const ValueKey('money-overdue-pay'),
            onPressed: () => ref
                .read(moneyFaceControllerProvider.notifier)
                .show(MoneyFace.payments),
            child: Text(l10n.moneyPayNow),
          ),
        ]),
      ),
    );
  }
}

/// The Invoices face's headline: open count, amount due, overdue count —
/// or "nothing open", which is the sentence most members want to read.
class InvoiceSummaryCard extends ConsumerWidget {
  const InvoiceSummaryCard({super.key, required this.exposure});

  final InvoiceExposure exposure;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final money = appFormatOf(context).moneyIn(exposure.currency);
    // #812 — the same explainer the issuers' hub opens.
    final howItWorks = invoiceJourneyOn(ref)
        ? TextButton.icon(
            key: const ValueKey('money-invoice-process'),
            onPressed: () => showInvoiceProcessSheet(context),
            icon: const Icon(Icons.help_outline, size: 18),
            label: Text(l10n.journeyHowButton),
          )
        : null;
    return Card(
      key: const ValueKey('money-invoice-summary'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: exposure.isEmpty
            ? Row(children: [
                Icon(Icons.check_circle_outline,
                    color: theme.colorScheme.primary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(l10n.moneyNothingOpen),
                ),
                // #1339 — the Expanded flexes; this button did not, and
                // at twice the text size its own icon and label pushed
                // the Row 87 px past the card. Flexible is a no-op at
                // normal scale — a loose fit takes the child's natural
                // width — and lets the label wrap instead of overflowing.
                if (howItWorks != null) Flexible(child: howItWorks),
              ])
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.moneyOpenInvoicesTitle,
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  if (exposure.open.isNotEmpty)
                    Text(
                      l10n.moneyOpenInvoicesSummary(
                            exposure.open.length,
                            money.formatMinor(exposure.dueCents),
                          ),
                      style: theme.textTheme.bodyLarge,
                    ),
                  // #4959 -- what the amount due leaves out, said.
                  if (exposure.unverified.isNotEmpty)
                    Text(
                      l10n.moneyAwaitingVerification(exposure.unverified.length),
                      key: const ValueKey('money-invoice-unverified'),
                    ),
                  if (exposure.overdue.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      l10n.moneyOverdueBanner(
                            exposure.overdue.length,
                            money.formatMinor(exposure.overdueCents),
                          ),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  // #3285 — both actions stay whole on a phone: they wrap.
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      ?howItWorks,
                      FilledButton.icon(
                        key: const ValueKey('money-summary-pay'),
                        onPressed: () => ref
                            .read(moneyFaceControllerProvider.notifier)
                            .show(MoneyFace.payments),
                        icon: const Icon(Icons.payments_outlined),
                        label: Text(l10n.moneyPayNow),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}
