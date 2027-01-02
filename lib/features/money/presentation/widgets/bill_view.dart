// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/read_only_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/presentation/widgets/event_validation_trail.dart';
import '../../../workspace/domain/payment_instructions.dart';
import '../../domain/account_standing.dart';
import '../../domain/bill_sections.dart';
import '../../domain/money_face.dart';
import '../../domain/month_parts.dart';
import '../../domain/statement.dart';
import '../invoice_status.dart';
import 'bill_invoiced_card.dart';
import 'bill_view_cards.dart';
import 'how_to_pay_tiles.dart';
import 'month_parts_note.dart';


/// The structured monthly bill (#132, ADR 0008): subscription, consumed
/// services, open positions awaiting validation, payments & credits, and
/// the balance footer. Grouping lives in [buildBillSections] so the PDF
/// export renders the exact same sections.
class BillView extends StatelessWidget {
  const BillView({
    super.key,
    required this.statement,
    required this.ledger,
    required this.pendingMoneyEvents,
    required this.currencyCode,
    required this.memberId,
    required this.nowPeriod,
    this.paymentInstructions = const PaymentInstructions(),
    this.onlinePaymentsEnabled = false,
    this.face,
    this.onPayOnline,
    this.settlement,
    this.standing,
    // #870 — an association collects a participation.
    this.association = false,
  });


  final Statement statement;

  /// How the member's account stands across months; null where the page says nothing of it. A month with nothing to pay
  /// is called settled only when nothing else is open and the account was read.
  final AccountStanding? standing;
  final List<LedgerEntry> ledger;
  final List<WorkspaceEvent> pendingMoneyEvents;
  final String currencyCode;
  final String memberId;

  /// The running month, read from `clockProvider` by the caller. Open
  /// positions only ever show on the CURRENT period, so letting this
  /// default to the wall clock made the section appear or vanish
  /// depending on the date the test ran.
  final String nowPeriod;

  /// #155 — the workspace's how-to-pay details; rendered below the
  /// balance footer only while the statement is outstanding.
  final PaymentInstructions paymentInstructions;

  /// Whether the workspace enabled online payments (0043 scaffolding). When
  /// true and the statement is outstanding, the how-to-pay card shows a
  /// "Pay online" button that calls [onPayOnline] with the owed amount.
  final bool onlinePaymentsEnabled;

  /// Called with the outstanding amount in cents when the member taps the
  /// online-payment button. Owned by the Money screen (it has the ref to
  /// start the provider order and open the approval URL).
  final void Function(int amountCents)? onPayOnline;

  /// #510 — the invoice covering this month, when one exists. From then
  /// on the DOCUMENT decides whether the month is settled: the payment
  /// that clears it is usually recorded in a later month, so the raw
  /// ledger balance of an invoiced-and-paid month would read
  /// outstanding forever.
  final PeriodSettlement? settlement;

  final bool association;

  /// #720 — render only the cards of one face; null keeps the whole bill
  /// (the flag-off column and the PDF export, which prints everything).
  final MoneyFace? face;


  @override
  Widget build(BuildContext context) {
    final currency = appFormatOf(context).moneyIn(currencyCode);

    final sections = buildBillSections(
      period: statement.period,
      memberId: memberId,
      ledger: ledger,
      pendingEvents: pendingMoneyEvents,
      nowPeriod: nowPeriod,
    );

    // #720 — the STATEMENT face is the whole bill as it stands; the
    // PAYMENTS face carries the balance and how to settle it. The
    // whole bill (face null) is both, for the classic column and the PDF.
    final showStatement = face == null || face == MoneyFace.statement;
    final showPayments = face == null || face == MoneyFace.payments;
    final balance = _BalanceFooter(statement: statement, settlement: settlement, standing: standing,
        money: currency.formatMinor, prominent: face != null);
    final cards = <Widget>[
      // #3913 — the ledger rows this version could not read, counted.
      UnreadableRowsNotice.area(ledgerArea(memberId)),
      if (face != null && (showStatement || showPayments)) balance,
      if (showStatement) ...[
        // At-a-glance usage for the current month (days included, used and
        // left) — the member's answer to "how much can I still book?".
        ..._planCards(currency.formatMinor),
        if (sections.serviceEntries.isNotEmpty)
          BillServicesCard(sections: sections, money: currency.formatMinor),
        if (sections.packageEntries.isNotEmpty)
          _PackagesCard(entries: sections.packageEntries, money: currency.formatMinor),
        if (sections.openPositions.isNotEmpty)
          _OpenPositionsCard(positions: sections.openPositions, money: currency.formatMinor),
        if (sections.creditEntries.isNotEmpty)
          _CreditsCard(entries: sections.creditEntries, money: currency.formatMinor),
        if (sections.invoicedEntries.isNotEmpty)
          BillInvoicedCard(entries: sections.invoicedEntries, money: currency.formatMinor),
        if (settlement != null)
          BillInvoiceCard(settlement: settlement!, money: currency.formatMinor),
      ],
      if (face == null) balance,
      if (showPayments &&
          // #155 — how to pay, only while something is owed (spec §7:
          // "shown on unpaid statements") and only when the owner configured
          // manual instructions or enabled online payments. An invoiced
          // month owes its invoice REMAINDER, not its ledger balance (#510).
          _owedCents > 0 &&
          (!paymentInstructions.isEmpty ||
              (onlinePaymentsEnabled && onPayOnline != null)))
        HowToPayCard(
          instructions: paymentInstructions,
          onPayOnline: onlinePaymentsEnabled && onPayOnline != null
              ? () => onPayOnline!(_owedCents)
              : null,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.md),
          cards[i],
        ],
      ],
    );
  }

  /// The plan's cards: the allowance and the plan with what was used beyond
  /// it. Without a plan it says so, and only what there is follows.
  List<Widget> _planCards(String Function(int cents) money) => [
    if (!statement.hasPlan) const BillNoPlanCard(),
    if (statement.hasAllowance)
      BillEntitlementCard(statement: statement, money: money),
    if (statement.hasPlan || BillSubscriptionCard.hasExtras(statement))
      BillSubscriptionCard(
        statement: statement,
        money: money,
        association: association,
      ),
  ];

  /// What the member still has to pay for this month, the amount the
  /// balance states: 0 while it is not known, so nothing is asked for.
  int get _owedCents {
    final balance = monthBalanceCents(statement.balanceCents, settlement) ?? 0;
    return balance < 0 ? -balance : 0;
  }
}

class _PackagesCard extends StatelessWidget {
  const _PackagesCard({required this.entries, required this.money});

  final List<LedgerEntry> entries;
  final String Function(int cents) money;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      key: const Key('packages-card'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.billPackages,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final entry in entries)
              BillLine(
                label: entry.description.isEmpty
                    ? (l10n.billPackages)
                    : entry.description,
                value: '−${money(entry.amountCents)}',
              ),
          ],
        ),
      ),
    );
  }
}

class _OpenPositionsCard extends StatelessWidget {
  const _OpenPositionsCard({required this.positions, required this.money});

  final List<OpenPosition> positions;
  final String Function(int cents) money;

  String _label(AppLocalizations l10n, WorkspaceEvent event) {
    switch (event.type) {
      case EventType.serviceCharge:
        final name = event.payload['name'] as String? ?? '';
        final quantity = (event.payload['quantity'] as num?)?.toInt() ?? 0;
        return '$name ×$quantity';
      case EventType.payment:
        return l10n.eventTypePayment;
      case EventType.expense:
        return l10n.eventTypeExpense;
      case EventType.expenseRepartition:
        return l10n.eventTypeExpenseRepartition;
      case EventType.expenseSchedule:
      case EventType.usageCorrection:
      case EventType.usageRecordDelete:
      case EventType.paymentTermsChange:
      case EventType.quota:
        return l10n.eventTypeQuota;
      // Nonfinancial and unknown events share the neutral fallback.
      default:
        return l10n.eventTypeAdjustment;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final pendingColor = Colors.amber.shade800;
    return Card(
      elevation: 0,
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: pendingColor),
        borderRadius: AppRadius.lgAll,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.billOpenPositions,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(color: pendingColor),
                  ),
                ),
                ReadOnlyChip(
                  label: l10n.billPendingBadge,
                  compact: true,
                  look: ChipThemeData(
                    labelStyle: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: pendingColor),
                    side: BorderSide(color: pendingColor),
                    backgroundColor: scheme.surface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final position in positions) ...[
              BillLine(
                label: _label(l10n, position.event),
                value: position.isCredit
                    ? '+${money(position.amountCents)}'
                    : '−${money(position.amountCents)}',
              ),
              // #841 — a member waiting on their own payment can see who
              // has already decided and how many are still owed, instead
              // of only that it is "pending".
              EventValidationTrail(
                eventId: position.event.id,
                showTitle: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CreditsCard extends StatelessWidget {
  const _CreditsCard({required this.entries, required this.money});

  final List<LedgerEntry> entries;
  final String Function(int cents) money;

  String _label(AppLocalizations l10n, LedgerEntry entry) {
    return switch (entry.category) {
      LedgerCategory.expense =>
        l10n.ledgerCategoryExpense,
      LedgerCategory.adjustment =>
        l10n.ledgerCategoryAdjustment,
      _ => l10n.eventTypePayment,
    };
  }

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
              l10n.billPaymentsCredits,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final entry in entries)
              BillLine(
                label: entry.description.isEmpty
                    ? _label(l10n, entry)
                    : entry.description,
                detail: appFormatOf(context).dates(DateShape.date).format(appFormatOf(context).wall(entry.on)),
                value: '+${money(entry.amountCents)}',
              ),
          ],
        ),
      ),
    );
  }
}

class _BalanceFooter extends StatelessWidget {
  const _BalanceFooter({
    required this.statement,
    required this.settlement,
    required this.standing,
    required this.money, this.prominent = false,
  });
  final Statement statement;

  /// How the account stands beyond this month, as the page around it gives it.
  final AccountStanding? standing;
  /// When set, the month's documents and what none of them holds decide
  /// the amount — not the month's ledger arithmetic (#510).
  final PeriodSettlement? settlement;
  final String Function(int cents) money;
  final bool prominent;
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    // Sign convention stays the statement's: negative = the member
    // owes. An open credit note reads as a positive balance — money the
    // workspace owes back — and never as outstanding.
    final balanceCents = monthBalanceCents(statement.balanceCents, settlement);
    final isSettled = balanceCents != null && balanceCents >= 0;
    // #4959 -- a document awaiting verification: the figure leaves out what it owes, so it never reads settled.
    final incomplete = balanceCents == null || monthCoverageIncomplete(settlement);
    final color = incomplete ? scheme.onSurfaceVariant : isSettled ? scheme.primary : scheme.error;
    final style = Theme.of(context)
        .textTheme
        .titleMedium
        ?.copyWith(fontWeight: FontWeight.bold, color: color);
    // "Settled" speaks of the person, not of one month: with an invoice open elsewhere, or an account that was not
    // read, the month's nothing is not called so.
    final state = balanceCents == null
        ? null
        : incomplete
        ? l10n.invoiceStatusUnverified
        : !isSettled
        ? l10n.billOutstanding
        : switch (standing) {
            AccountStanding.owes => l10n.billInvoiceStillOpen,
            AccountStanding.unknown => null,
            _ => l10n.billSettled,
          };
    final content = <Widget>[
            Text(l10n.bookReportBalance, style: prominent
                ? Theme.of(context).textTheme.titleMedium : style),
            // An amount that could not be read stands in no state: the words below say why there is none.
            if (state != null) ReadOnlyChip(
              label: state,
              compact: true,
              look: ChipThemeData(
                labelStyle: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
                side: BorderSide(color: color),
              ),
            ),
            Text(balanceCents == null ? '—' : money(balanceCents), style: prominent
                ? Theme.of(context).textTheme.headlineSmall?.strong.copyWith(color: color)
                : style),
    ];
    return Card(
      key: prominent ? const ValueKey('money-month-balance') : null,
      color: prominent ? scheme.surfaceContainer : null,
      child: Padding(
        padding: prominent ? AppSpacing.xlAll : const EdgeInsets.all(AppSpacing.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (prominent) ...[
            Wrap(spacing: AppSpacing.md, runSpacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center, children: content.take(content.length - 1).toList()),
            const SizedBox(height: AppSpacing.md),
            content.last,
          ] else
            Wrap(spacing: AppSpacing.md, runSpacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center, children: content),
          if (monthCoverageIncomplete(settlement)) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(l10n.billBalanceIncomplete, key: const ValueKey('bill-balance-incomplete')),
          ],
          if (monthPartsOf(settlement).isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            MonthPartsNote(settlement: settlement, money: money),
          ],
        ]),
      ),
    );
  }
}
