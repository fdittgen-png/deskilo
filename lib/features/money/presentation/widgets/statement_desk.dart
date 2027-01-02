// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3627 (desk M8) — the month at the desk: a dashboard of the statement's
// figures (the balance, what was used of what is included, the subscription,
// the other charges, the payments and credits) over the lines of the month as
// a records table. What was charged and what was paid stand apart, one by one
// ([statementMovements]), beside the figures the server computed
// (`member_statement`), all signed as the balance is — negative is owed — so
// the lines add up to the balance above them. A tile shows only its own lines; choosing it again shows all.
// #4851 — once an invoice covers the month, the invoice decides the balance,
// as on the phone (one rule, [monthBalanceCents]), and its card is shown.
// #4863 — a tile is a button only where choosing it changes the table.
// #5222 — the balance note speaks of the month; the account across months
// stands beside it in words, with a way to its open invoices; a quota or a
// subscription the member does not have is no tile.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/dashboard_grid.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/account_standing.dart';
import '../../domain/member_account.dart';
import '../../domain/month_parts.dart';
import '../../domain/statement.dart';
import '../../domain/statement_movements.dart';
import '../invoice_status.dart';
import 'bill_view_cards.dart';
import 'month_parts_note.dart';

/// #5222 -- the note under the account across months, by its standing.
String _accountNote(AppLocalizations l, MemberAccount? account) => switch (accountStandingOf(account)) {
  AccountStanding.unknown => l.statementDeskAccountUnknown,
  AccountStanding.owes => l.statementDeskAccountOwes(account!.openInvoices.length),
  AccountStanding.coveredByCredit => l.statementDeskAccountCovered,
  AccountStanding.inFavour => l.statementDeskAccountInFavour,
  AccountStanding.settled => l.statementDeskAccountSettled,
};

/// The one line under the month's balance: owed, a credit, or settled — by
/// the statement's own sign rule (negative is owed), the figure itself
/// unchanged; said of the month only (#5222).
String _balanceNote(AppLocalizations l, int balanceCents) => balanceCents < 0
    ? l.statementDeskBalanceOwed
    : balanceCents > 0
    ? l.statementDeskBalanceCredit
    : l.statementDeskBalanceSettled;

/// Whether the month has a line the tiles do not already show: the
/// subscription is a tile of its own, and a sum not read one by one has no lines.
bool _hasMovements(List<StatementLine> lines) => lines.any(
  (line) =>
      line.kind != StatementLineKind.subscription &&
      line.kind != StatementLineKind.unread,
);

/// What a line of the month is, and the tile it belongs to. [unread] is the sum of charges and payments that could not
/// be read one by one: it is no tile's figure, as nobody can say what of it is which.
enum StatementLineKind { subscription, overage, supplement, charge, credits, unread }

/// The lines of the tile "Other charges".
const _charges = {StatementLineKind.overage, StatementLineKind.supplement, StatementLineKind.charge};

/// The words of [m]: what the entry says of itself, or what the line stands for.
String _movementLabel(AppLocalizations l, StatementMovement m) => switch (m.kind) {
  StatementMovementKind.charge || StatementMovementKind.payment => switch (m.entry) {
    LedgerEntry(:final description) when description.isNotEmpty => description,
    LedgerEntry(category: LedgerCategory.subscription) => l.ledgerCategorySubscription,
    LedgerEntry(category: LedgerCategory.overage) => l.ledgerCategoryOverage,
    LedgerEntry(category: LedgerCategory.adjustment) => l.ledgerCategoryAdjustment,
    LedgerEntry(category: LedgerCategory.expense || LedgerCategory.reimbursement) => l.ledgerCategoryExpense,
    LedgerEntry(category: LedgerCategory.refund) => l.statementDeskPaidBack,
    LedgerEntry(category: LedgerCategory.payment) => l.eventTypePayment,
    _ => l.statementDeskCharges,
  },
  StatementMovementKind.unread => l.statementDeskLedgerUnread,
  StatementMovementKind.ownInvoice => l.statementDeskOwnInvoice,
  StatementMovementKind.movedCharges => l.statementDeskMovedCharges,
  StatementMovementKind.usedForInvoices => l.statementDeskUsedForInvoices,
  StatementMovementKind.paidOnInvoices => l.statementDeskPaidOnInvoices,
  StatementMovementKind.creditedOnInvoices => l.statementDeskCreditedOnInvoices,
  StatementMovementKind.paidBack => l.statementDeskPaidBack,
  StatementMovementKind.invoiceRest => l.statementDeskInvoiceRest,
};

/// The tile the line of [m] belongs to.
StatementLineKind _kindOf(StatementMovement m) => switch (m.kind) {
  StatementMovementKind.charge ||
  StatementMovementKind.ownInvoice ||
  StatementMovementKind.movedCharges ||
  StatementMovementKind.invoiceRest => StatementLineKind.charge,
  StatementMovementKind.unread => StatementLineKind.unread,
  StatementMovementKind.payment ||
  StatementMovementKind.usedForInvoices ||
  StatementMovementKind.paidOnInvoices ||
  StatementMovementKind.creditedOnInvoices ||
  StatementMovementKind.paidBack => StatementLineKind.credits,
};

/// One line of the month: a figure of the statement, signed as the balance.
typedef StatementLine = ({
  String id,
  StatementLineKind kind,
  String label,
  int cents,
});

/// The month's lines, charges and payments apart: their sum is the balance the
/// page shows. [entries] is the member's account, null while it was not read;
/// [settlement] holds the invoices of the month.
@visibleForTesting
List<StatementLine> statementLines(
  AppLocalizations l,
  Statement s, {
  List<LedgerEntry>? entries,
  PeriodSettlement? settlement,
}) => [
  // #5222 -- no subscription, no line: a fee of zero is not a figure of the month
  if (s.feeCents != 0)
    (
      id: 'fee',
      kind: StatementLineKind.subscription,
      label: l.ledgerCategorySubscription,
      cents: -s.feeCents,
    ),
  if (s.overageCents != 0)
    (
      id: 'overage',
      kind: StatementLineKind.overage,
      label: l.billOverage(s.extraHalfDays),
      cents: -s.overageCents,
    ),
  for (final (id, label, cents) in [
    ('accessories', l.billAccessorySupplements, s.accessorySupplementCents),
    ('levels', l.levelSupplementLabel, s.levelSupplementCents),
    ('offices', l.officeSupplementLabel, s.officeSupplementCents),
    ('desks', l.deskSupplementLabel, s.deskSupplementCents),
  ])
    if (cents != 0)
      (id: id, kind: StatementLineKind.supplement, label: label, cents: -cents),
  for (final m in statementMovements(s, entries: entries, settlement: settlement))
    (id: m.id, kind: _kindOf(m), label: _movementLabel(l, m), cents: m.cents),
];

class StatementDesk extends StatefulWidget {
  const StatementDesk({
    super.key,
    required this.statement,
    required this.currencyCode,
    this.entries,
    this.settlement,
    this.cards = const [],
    this.account,
    this.showAccount = false,
    this.onOpenInvoices,
  });

  final Statement statement;
  final String currencyCode;

  /// The member's account, entry by entry; null while it could not be read whole.
  final List<LedgerEntry>? entries;

  /// The invoice covering the month, when one does (#510): it decides the
  /// balance and is shown as the phone shows it.
  final PeriodSettlement? settlement;

  /// The month's other cards, as the phone shows them above or below the
  /// bill: the online attempts and the account across months.
  final List<Widget> cards;

  /// #5222 -- the member's account across months (#512), in [currencyCode]; null while it is not read.
  final MemberAccount? account;

  /// Whether the account tile is drawn: the member's own statement. Off, the month stands alone, as before.
  final bool showAccount;

  /// Opens the member's open invoices; null where they have no page of their own here.
  final VoidCallback? onOpenInvoices;

  @override
  State<StatementDesk> createState() => _StatementDeskState();
}

class _StatementDeskState extends State<StatementDesk> {
  /// The kinds of line the table is narrowed to; null shows all of them.
  Set<StatementLineKind>? _only;

  /// Narrows the table to [kinds], or widens it again when it shows them already.
  void _choose(Set<StatementLineKind> kinds) =>
      setState(() => _only = setEquals(_only, kinds) ? null : kinds);

  /// The month's balance as a figure, with what it means for the person or what it leaves out.
  Widget _balanceTile(AppLocalizations l, String Function(int cents) money) {
    final balance = monthBalanceCents(widget.statement.balanceCents, widget.settlement);
    return KpiTile(
      label: l.bookReportBalance,
      figure: balance == null ? '—' : money(balance),
      // #4959 -- a document awaiting verification is not in the figure: said, never read as settled.
      note: monthCoverageIncomplete(widget.settlement)
          ? l.billBalanceIncomplete
          : balance == null
          ? null // the words under the figures say why
          : _balanceNote(l, balance),
      figureKey: const ValueKey('statement-desk-balance'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = widget.statement;
    final money = appFormatOf(context).moneyIn(widget.currencyCode);
    final lines = statementLines(l, s, entries: widget.entries, settlement: widget.settlement);
    final shown = [
      for (final line in lines)
        if (_only?.contains(line.kind) ?? true) line,
    ];
    int sumOf(Set<StatementLineKind> kinds) =>
        lines.fold<int>(0, (sum, line) => kinds.contains(line.kind) ? sum + line.cents : sum);
    final charged = lines.any((line) => _charges.contains(line.kind));
    final allowance = s.includedHalfDays + s.grantedHalfDays;
    final drawn = _hasMovements(lines);
    // #4863 — choosing a tile filters the table: only a tile whose lines
    // the drawn table holds is a button.
    VoidCallback? choose(Set<StatementLineKind> kinds) =>
        drawn && lines.any((line) => kinds.contains(line.kind)) ? () => _choose(kinds) : null;
    final settlement = widget.settlement;
    final account = widget.account;
    // #5222 -- no included days and none used: the member has no quota to show; no fee: no subscription
    final hasQuota = allowance != 0 || (s.hasPlan && s.usedHalfDays != 0);
    final hasSubscription = s.feeCents != 0;
    final openInvoices = account?.openInvoices.isNotEmpty ?? false;
    final top = <Widget>[
        DashboardGrid(
          minTileWidth: kpiTileMinWidth,
          children: [
            _balanceTile(l, money.formatMinor),
            if (widget.showAccount)
              KpiTile(
                label: l.statementDeskAccountTitle,
                // the account's own currency is the space's, as the month's: never netted with another
                figure: account == null ? '—' : money.formatMinor(account.netPositionCents),
                note: _accountNote(l, account),
                figureKey: const ValueKey('statement-desk-account'),
                tapKey: const ValueKey('statement-desk-tile-account'),
                onTap: openInvoices ? widget.onOpenInvoices : null,
              ),
            if (hasQuota)
            KpiTile(
              label: l.entitlementTitle,
              figure: l.statementDeskUsed(s.usedHalfDays, allowance),
              figureKey: const ValueKey('statement-desk-used'),
              tapKey: const ValueKey('statement-desk-tile-overage'),
              onTap: choose(const {StatementLineKind.overage}),
            ),
            if (hasSubscription)
            KpiTile(
              label: l.ledgerCategorySubscription,
              figure: money.formatMinor(-s.feeCents),
              tapKey: const ValueKey('statement-desk-tile-subscription'),
              onTap: choose(const {StatementLineKind.subscription}),
            ),
            if (charged)
              KpiTile(
                label: l.statementDeskCharges,
                figure: money.formatMinor(sumOf(_charges)),
                figureKey: const ValueKey('statement-desk-charges'),
                tapKey: const ValueKey('statement-desk-tile-charges'),
                onTap: choose(_charges),
              ),
            KpiTile(
              label: l.billPaymentsCredits,
              // what was not read one by one is not known to be a payment
              figure: widget.entries == null ? '—' : money.formatMinor(sumOf(const {StatementLineKind.credits})),
              note: widget.entries == null && s.creditsCents != 0
                  ? l.labelWithValue(l.statementDeskLedgerUnread, money.formatMinor(s.creditsCents))
                  : null,
              figureKey: const ValueKey('statement-desk-credits'),
              tapKey: const ValueKey('statement-desk-tile-credits'),
              onTap: choose(const {StatementLineKind.credits}),
            ),
          ],
        ),
        if (monthPartsOf(settlement).isNotEmpty)
          MonthPartsNote(settlement: settlement, money: money.formatMinor),
        if (!s.hasPlan) const BillNoPlanCard(),
        if (settlement != null)
          BillInvoiceCard(settlement: settlement, money: money.formatMinor),
        ...widget.cards,
    ];
    final above = Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: dashboardGap,
        children: top,
      ),
    );
    if (!drawn) {
      return ListView(
        children: [
          above,
          Text(
            l.statementDeskNoMovements,
            key: const ValueKey('statement-desk-no-movements'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      );
    }
    return RecordsTable<StatementLine>(
      key: const ValueKey('statement-desk-lines'),
      tableId: 'statement-lines',
      // The figures and the cards scroll away with the lines.
      above: above,
      rows: shown,
      keyOf: (line) => line.id,
      searchText: (line) => line.label,
      onOpen: (line) => _choose({line.kind}),
      cardBuilder: (context, line) => ListTile(
        title: Text(line.label),
        trailing: Text(money.formatMinor(line.cents)),
      ),
      empty: const SizedBox.shrink(),
      amountOf: (line) =>
          (currency: widget.currencyCode, minor: line.cents),
      amountColumn: 'amount',
      formatAmount: (code, minor) =>
          appFormatOf(context).moneyIn(code).formatMinor(minor),
      columns: [
        RecordColumn(
          id: 'line',
          label: l.statementDeskColLine,
          flex: 3,
          hideable: false,
          sortKey: (line) => line.kind.index,
          cell: (_, line) => Text(line.label),
        ),
        RecordColumn(
          id: 'amount',
          label: l.financesColumnAmount,
          kind: RecordColumnKind.number,
          rank: 0,
          flex: 2,
          sortKey: (line) => line.cents,
          cell: (_, line) => Text(money.formatMinor(line.cents)),
        ),
      ],
    );
  }
}
