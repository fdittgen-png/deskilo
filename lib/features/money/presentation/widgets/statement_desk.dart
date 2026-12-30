// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3627 (desk M8) — the month at the desk: a dashboard of the statement's
// figures (the balance, what was used of what is included, the subscription,
// the payments and credits) over the lines of the month as a records table.
// Every line is a figure the server computed (`member_statement`), signed as
// the balance is — negative is owed — so the lines add up to the balance
// under them. A tile shows only its own lines; choosing it again shows all.
// #4851 — once an invoice covers the month, the invoice decides the balance,
// as on the phone (one rule, [monthBalanceCents]), and its card is shown.
// #4863 — a tile is a button only where choosing it changes the table.
// #5222 — the balance note speaks of the month; the account across months
// stands beside it in words, with a way to its open invoices; a quota or a
// subscription the member does not have is no tile.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/dashboard_grid.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/account_standing.dart';
import '../../domain/member_account.dart';
import '../../domain/month_parts.dart';
import '../../domain/statement.dart';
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
/// subscription and the payments and credits are tiles of their own.
bool _hasMovements(List<StatementLine> lines) => lines.any(
  (line) =>
      line.kind != StatementLineKind.subscription &&
      line.kind != StatementLineKind.credits,
);

/// What a line of the month is, and the tile it belongs to.
enum StatementLineKind { subscription, overage, supplement, credits }

/// One line of the month: a figure of the statement, signed as the balance.
typedef StatementLine = ({
  String id,
  StatementLineKind kind,
  String label,
  int cents,
});

/// The month's lines, from the statement alone: their sum is its balance.
@visibleForTesting
List<StatementLine> statementLines(AppLocalizations l, Statement s) => [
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
  (
    id: 'credits',
    kind: StatementLineKind.credits,
    label: l.billPaymentsCredits,
    cents: s.creditsCents,
  ),
];

class StatementDesk extends StatefulWidget {
  const StatementDesk({
    super.key,
    required this.statement,
    required this.currencyCode,
    this.settlement,
    this.onRetryMonth,
    this.cards = const [],
    this.account,
    this.showAccount = false,
    this.onOpenInvoices,
  });

  final Statement statement;
  final String currencyCode;

  /// The invoice covering the month, when one does (#510): it decides the
  /// balance and is shown as the phone shows it.
  final PeriodSettlement? settlement;

  /// Reads the month again after what no invoice holds could not be read.
  final VoidCallback? onRetryMonth;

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
  StatementLineKind? _only;

  void _choose(StatementLineKind kind) =>
      setState(() => _only = _only == kind ? null : kind);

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
    final lines = statementLines(l, s);
    final shown = [
      for (final line in lines)
        if (_only == null || line.kind == _only) line,
    ];
    final allowance = s.includedHalfDays + s.grantedHalfDays;
    final drawn = _hasMovements(lines);
    // #4863 — choosing a tile filters the table: only a tile whose lines
    // the drawn table holds is a button.
    VoidCallback? choose(StatementLineKind kind) =>
        drawn && lines.any((line) => line.kind == kind) ? () => _choose(kind) : null;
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
              onTap: choose(StatementLineKind.overage),
            ),
            if (hasSubscription)
            KpiTile(
              label: l.ledgerCategorySubscription,
              figure: money.formatMinor(-s.feeCents),
              tapKey: const ValueKey('statement-desk-tile-subscription'),
              onTap: choose(StatementLineKind.subscription),
            ),
            KpiTile(
              label: l.billPaymentsCredits,
              figure: money.formatMinor(s.creditsCents),
              tapKey: const ValueKey('statement-desk-tile-credits'),
              onTap: choose(StatementLineKind.credits),
            ),
          ],
        ),
        if (monthPartsOf(settlement).isNotEmpty)
          MonthPartsNote(settlement: settlement, money: money.formatMinor, onRetry: widget.onRetryMonth),
        if (!s.hasPlan) const BillNoPlanCard(),
        if (settlement != null)
          BillInvoiceCard(settlement: settlement, money: money.formatMinor),
        ...widget.cards,
    ];
    return LayoutBuilder(
      builder: (context, constraints) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The figures and the cards give way to the table: at most half
        // the height, scrolled when they need more.
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: constraints.maxHeight / 2),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, w) in top.indexed) ...[
                  if (i > 0) const SizedBox(height: dashboardGap),
                  w,
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: dashboardGap * 2),
        Expanded(
          child: !drawn
              ? Center(
                  child: Text(
                    l.statementDeskNoMovements,
                    key: const ValueKey('statement-desk-no-movements'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              : RecordsTable<StatementLine>(
            key: const ValueKey('statement-desk-lines'),
            tableId: 'statement-lines',
            rows: shown,
            keyOf: (line) => line.id,
            searchText: (line) => line.label,
            onOpen: (line) => _choose(line.kind),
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
                flex: 2,
                numeric: true,
                sortKey: (line) => line.cents,
                cell: (_, line) => Text(money.formatMinor(line.cents)),
              ),
            ],
          ),
        ),
      ],
    ),
    );
  }
}
