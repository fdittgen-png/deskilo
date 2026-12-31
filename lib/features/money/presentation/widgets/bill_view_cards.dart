// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 — the bill's own cards: the invoice, the entitlements, the
// subscription and the consumed services, and the line they share with
// [BillView]'s other cards.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/overage_policy.dart';
import '../../domain/bill_sections.dart';
import '../../domain/invoice_line_text.dart';
import '../../domain/month_parts.dart';
import '../../domain/statement.dart';
import '../invoice_status.dart';
import '../period_label.dart';
import '../report_strings_l10n.dart';
import 'month_parts_note.dart';

/// #510 — the month's invoice as the member reads it: number, state
/// chip, total, what was paid and what remains. A NEGATIVE document is
/// a credit note (#508): the workspace owes the refund, the member owes
/// nothing.
class BillInvoiceCard extends StatelessWidget {
  const BillInvoiceCard({
    super.key,
    required this.settlement,
    required this.money,
  });

  final PeriodSettlement settlement;
  final String Function(int cents) money;

  @override
  Widget build(BuildContext context) {
    if (settlement.documents.length > 1) return _monthDocuments(context);
    final l10n = context.l10n;
    final invoice = settlement.invoice;
    final isCreditNote = invoice.isCreditNote;
    final title = isCreditNote
        ? (l10n.billCreditNoteCard(invoice.number))
        : (l10n.billInvoiceCard(invoice.number));
    return Card(
      key: const ValueKey('bill-invoice-card'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                invoiceStatusChip(context, settlement.lifecycle),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            BillLine(
              label: l10n.billInvoiceTotal,
              detail: appFormatOf(context).dates(DateShape.date).format(appFormatOf(context).wall(invoice.issuedAt)),
              value: money(invoice.totalCents),
            ),
            ...invoiceBalanceLines(l10n, settlement.balance, money),
            if (isCreditNote) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                switch (settlement.lifecycle) {
                  InvoiceLifecycle.refunded => l10n.billCreditNoteRefunded,
                  InvoiceLifecycle.takenOffInvoice => l10n.journeyClosedTakenOff,
                  _ => l10n.billCreditNoteDue,
                },
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// #4957 -- several documents charge the month (its subscription ahead, its usage after): each with its state and
  /// what it still owes, opened by a tap, and what the month still owes in all.
  Widget _monthDocuments(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('bill-invoice-card'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.billMonthDocuments, style: theme.textTheme.sectionTitle),
            const SizedBox(height: AppSpacing.xs),
            for (final d in settlement.documents)
              InkWell(
                key: ValueKey('bill-invoice-doc-${d.invoice.id}'),
                onTap: () => openRecordOver(context, Routes.invoice(d.invoice.id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(d.invoice.isCreditNote
                            ? l10n.billCreditNoteCard(d.invoice.number)
                            : l10n.billInvoiceCard(d.invoice.number)),
                      ),
                      invoiceStatusChip(context, d.lifecycle),
                      const SizedBox(width: AppSpacing.sm),
                      Text(d.balance.remainingUnknown ? l10n.invoiceStatusUnverified : money(d.balance.remainingCents)),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            // What none of the documents holds is in the amount below them: named here, so the column adds up.
            for (final (:kind, :cents) in [
              if (settlement.unbilled case final part?) ...[
                (kind: MonthPartKind.notInvoiced, cents: part.chargesCents),
                (kind: MonthPartKind.notAssigned, cents: part.paymentsCents + part.creditsCents),
              ],
            ])
              if (cents != 0) Text(monthPartWords(l10n, kind, money(cents))),
            BillLine(
              key: const ValueKey('bill-month-remaining'),
              label: l10n.billMonthRemaining,
              value: switch (monthBalanceCents(0, settlement)) { final cents? => money(-cents), null => '—' },
              emphasized: true,
            ),
          ],
        ),
      ),
    );
  }
}

/// #4854 — under an invoice's total, what was credited, what was paid and
/// what remains, once any of it moved the balance; nothing otherwise. The
/// bill's invoice card and the invoice sheet say it with these same lines.
List<Widget> invoiceBalanceLines(
  AppLocalizations l10n,
  InvoiceBalance balance,
  String Function(int cents) money,
) => [
  if (balance.showsRemainder) ...[
    if (balance.creditedCents > 0)
      BillLine(
        key: const ValueKey('invoice-balance-credited'),
        label: l10n.billInvoiceCredited,
        value: money(-balance.creditedCents),
      ),
    if (balance.paidCents > 0)
      BillLine(
        key: const ValueKey('invoice-balance-paid'),
        label: l10n.billInvoicePaid,
        value: money(balance.paidCents),
      ),
    BillLine(
      key: const ValueKey('invoice-balance-remaining'),
      label: l10n.billInvoiceRemaining,
      // #4959 -- an unverified match leaves the remainder unknown: said, never shown as an amount
      value: balance.remainingUnknown ? l10n.invoiceStatusUnverified : money(balance.remainingCents),
      emphasized: true,
    ),
  ],
];

/// The prominent "this month" usage card: the days included in the
/// subscription, how many are used, and how many are left — plus a
/// policy-aware footer (pay-as-you-go rate, or a full-cap hint). Days are
/// half-days ÷ 2, so a single booked morning reads as 0.5 days.
class BillEntitlementCard extends StatelessWidget {
  const BillEntitlementCard({
    super.key,
    required this.statement,
    required this.money,
  });

  final Statement statement;
  final String Function(int cents) money;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context).textTheme;
    final fmt = appFormatOf(context).numbers()..maximumFractionDigits = 1;
    String days(int halfDays) => fmt.format(halfDays / 2);

    final cap = statement.capHalfDays;
    final used = statement.usedHalfDays;
    final overCap = used > cap;
    final progress = cap <= 0
        ? (used > 0 ? 1.0 : 0.0)
        : (used / cap).clamp(0.0, 1.0);
    final barColor = overCap ? scheme.error : scheme.primary;

    final left = statement.remainingHalfDays;
    final usedLabel = l10n.entitlementDaysUsed(days(used), cap / 2, days(cap));
    final leftLabel = l10n.entitlementDaysLeft(left / 2, days(left));

    // Policy-aware footer, precomputed to a plain string (keeps the
    // no-hardcoded-strings lint happy — no interpolation inside Text()).
    String? footer;
    switch (statement.overagePolicy) {
      case OveragePolicy.payg:
        // The band overage rate is per half-day; a whole extra day is two.
        final perDay = money(statement.overageRateCents * 2);
        footer = l10n.entitlementPaygRate(perDay);
      case OveragePolicy.blocked:
        if (statement.isCapReached) {
          footer = l10n.entitlementBlockedFull;
        }
      case OveragePolicy.package:
        if (statement.isCapReached) {
          footer = l10n.entitlementPackageFull;
        }
    }

    return Card(
      key: const Key('entitlement-card'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.entitlementTitle,
              style: theme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    usedLabel,
                    style: theme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    leftLabel,
                    style: theme.bodyMedium?.copyWith(color: barColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ClipRRect(
              borderRadius: AppRadius.smAll,
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: scheme.surfaceContainerHighest,
                color: barColor,
              ),
            ),
            if (footer != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                footer,
                style: theme.bodySmall?.copyWith(
                  color: overCap ? scheme.error : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Says that the reader has no plan, where the plan and its half-days would
/// stand.
class BillNoPlanCard extends StatelessWidget {
  const BillNoPlanCard({super.key});

  @override
  Widget build(BuildContext context) => Card(
    key: const Key('no-plan-card'),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Text(
        context.l10n.billNoPlan,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ),
  );
}

/// The month's plan fee with what was used beyond it; without a plan, only
/// what was used and is charged for itself.
class BillSubscriptionCard extends StatelessWidget {
  const BillSubscriptionCard({
    super.key,
    required this.statement,
    required this.money,
    required this.association,
  });

  final bool association;

  final Statement statement;
  final String Function(int cents) money;

  /// Whether [statement] charges anything besides a plan: half-days beyond
  /// it, or a priced place or accessory.
  static bool hasExtras(Statement statement) =>
      statement.extraHalfDays > 0 ||
      statement.accessorySupplementCents > 0 ||
      statement.levelSupplementCents > 0 ||
      statement.officeSupplementCents > 0 ||
      statement.deskSupplementCents > 0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (statement.hasPlan) BillLine(
              label: subscriptionLabel(
                reportStringsOf(l10n, formatLocale: appFormatOf(context).locale),
                statement.subscriptionPct,
                association: association,
                month: monthNameOf(l10n.localeName, statement.period),
              ),
              value: '−${money(statement.feeCents)}',
              emphasized: true,
            ),
            if (statement.hasPlan) BillLine(
              label: l10n.billEntitlement(
                statement.usedHalfDays,
                statement.includedHalfDays,
                statement.openDays,
              ),
              value: '',
            ),
            if (statement.extraHalfDays > 0)
              BillLine(
                label: l10n.billOverage(statement.extraHalfDays),
                value: '−${money(statement.overageCents)}',
              ),
            // #170 — priced seat accessories per booked half-day; the
            // server only emits a non-zero amount while the owner has the
            // accessorySupplements feature on.
            if (statement.accessorySupplementCents > 0)
              BillLine(
                label: l10n.billAccessorySupplements,
                value: '−${money(statement.accessorySupplementCents)}',
              ),
            // 0050 — whole-level reservations priced per half-day.
            if (statement.levelSupplementCents > 0)
              BillLine(
                label: l10n.levelSupplementLabel,
                value: '−${money(statement.levelSupplementCents)}',
              ),
            // 0057 — whole-office reservations priced per half-day.
            if (statement.officeSupplementCents > 0)
              BillLine(
                label: l10n.officeSupplementLabel,
                value: '−${money(statement.officeSupplementCents)}',
              ),
            // 0059 — whole-desk reservations priced per half-day.
            if (statement.deskSupplementCents > 0)
              BillLine(
                label: l10n.deskSupplementLabel,
                value: '−${money(statement.deskSupplementCents)}',
              ),
          ],
        ),
      ),
    );
  }
}

class BillServicesCard extends StatelessWidget {
  const BillServicesCard({
    super.key,
    required this.sections,
    required this.money,
  });

  final BillSections sections;
  final String Function(int cents) money;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.billServices,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final entry in sections.serviceEntries)
              BillLine(
                label: entry.description.isEmpty
                    ? (l10n.eventTypeServiceCharge)
                    : entry.description,
                value: '−${money(entry.amountCents)}',
              ),
            const Divider(),
            BillLine(
              label: l10n.billServicesTotal,
              value: '−${money(sections.servicesTotalCents)}',
              emphasized: true,
            ),
          ],
        ),
      ),
    );
  }
}

class BillLine extends StatelessWidget {
  const BillLine({
    super.key,
    required this.label,
    required this.value,
    this.detail,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final String? detail;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final style = emphasized ? theme.titleSmall : theme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: style),
                if (detail != null) Text(detail!, style: theme.bodySmall),
              ],
            ),
          ),
          Text(value, style: style),
        ],
      ),
    );
  }
}
