// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 — the movements of one statement, the work list of a person who
// reconciles: each with where it stands and, for money in still open, the
// invoice it most likely settles and why, matched once per load. The
// movements whose structured reference names one invoice for exactly what
// it owes are confirmed in one press; every other one by itself. A
// reconciled movement out is undone by the person who may reconcile, with a
// reason. While a decision is sent nothing else can be pressed; a reader
// who may not match or reconcile sees the list and no door.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/problem_report.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_split_plan.dart';
import '../../domain/bank/bank_split_proposal.dart';
import '../../domain/bank/bank_statement_check.dart';
import '../../providers/bank_statement_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart' show memberNamesProvider;
import '../../providers/recorded_bank_lines.dart' show BankMovementWords;
import '../bank_labels.dart';
import '../bank_reconciliation_words.dart';
import 'bank_batch_dialog.dart';
import 'bank_invoice_list.dart';
import 'bank_line_decisions.dart';
import 'bank_reconciliation_button.dart';
import 'bank_review_sending.dart';
import 'bank_split_review.dart';
import 'bank_statement_check_note.dart';
import 'bank_supplier_refund_dialog.dart';
import 'recurring_cost_form.dart';

/// The share of the screen's height the work list sheet takes: room for a
/// long list that scrolls within it.
const double _sheetHeightShare = 0.85;

@visibleForTesting
class BankLinesView extends ConsumerStatefulWidget {
  const BankLinesView({
    required this.workspaceId,
    required this.statement,
    required this.canMatch,
    required this.canReconcile,
    this.canRecordBill = false,
    this.panes = false,
    this.onClose,
    this.answerWait = bankAnswerWait,
    super.key,
  });

  /// #5136 -- on the bank page: the view fills the room it is given, and its
  /// close button returns to the statements through this. Null in a sheet or
  /// a dialog, which the close button leaves.
  final VoidCallback? onClose;

  /// How long a review waits for the server before it offers to check.
  final Duration answerWait;

  /// #3616 — at the desk: the movements on the left, the open invoices of
  /// the chosen one on the right; choosing one is a proposal confirmed in
  /// the match dialog.
  final bool panes;

  final String workspaceId;
  final StoredBankStatement statement;

  /// The person may match money in (issueInvoices).
  final bool canMatch;

  /// The person may reconcile money out (recordOutgoingPayments).
  final bool canReconcile;

  /// #5201 -- purchases are on and the person captures supplier bills (managePurchases).
  final bool canRecordBill;

  @override
  ConsumerState<BankLinesView> createState() => _BankLinesViewState();
}

class _BankLinesViewState extends ConsumerState<BankLinesView> {
  bool _busy = false;

  /// #3616 — the movement chosen on the left, at the desk.
  String? _chosen;

  String get _statementId => widget.statement.id;

  void _changed() => ref
    ..invalidate(bankWorkListProvider(_statementId))
    ..invalidate(bankStatementsProvider(widget.workspaceId))
    ..invalidate(invoiceMatchesProvider)
    ..invalidate(invoicesProvider);

  /// Runs [send] with every control disabled, then reloads the list.
  Future<bool> _guarded(String message, Future<void> Function() send) async {
    setState(() => _busy = true);
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: message,
      errorText: causeUnknown(context.l10n, context.l10n.bankMatchFailed),
      action: send,
    );
    if (!mounted) return ok;
    _changed();
    if (mounted) setState(() => _busy = false);
    return ok;
  }

  /// Shows the sure matches and sends what the person confirms of them; the
  /// list of them says itself what was not saved.
  Future<void> _confirmAll(List<BankWorkItem> batch) async {
    setState(() => _busy = true);
    final sent = await showBankBatchDialog(context, batch, send: ref.read(bankImportCommandsProvider).confirmSureMatches);
    if (!mounted) return;
    setState(() => _busy = false);
    if (sent.isEmpty) return;
    _changed();
    if (sent.every((l) => l.status == BankLineStatus.matched)) {
      AppSnack.success(context, context.l10n.bankConfirmedReferences(sent.length));
    }
  }

  bool _actionable(StoredBankLine line) => switch (line.status) {
    // A supplier's refund is matched and undone by who records outgoing payments.
    _ when line.supplierMoney.refunds.isNotEmpty => widget.canReconcile,
    BankLineStatus.open when line.supplierMoney.credits.isNotEmpty && widget.canReconcile => true,
    BankLineStatus.review => widget.canMatch,
    BankLineStatus.open =>
      line.isMoneyIn ? widget.canMatch : widget.canReconcile,
    BankLineStatus.recorded => line.isMoneyIn && widget.canMatch,
    BankLineStatus.reconciled => widget.canReconcile,
    // #2380 — a confirmed match of money in is undone by whoever matches.
    BankLineStatus.matched => line.isMoneyIn && widget.canMatch,
    // A match awaiting approval opens to say where its money goes; nothing is decided here.
    BankLineStatus.pending => line.allocations.isNotEmpty && widget.canMatch,
    // #5136 L9 -- a payout's arrival or a movement set aside is reopened by the right of its direction.
    BankLineStatus.payout || BankLineStatus.setAside => line.isMoneyIn ? widget.canMatch : widget.canReconcile,
    _ => false,
  };

  /// Whether [line] is money in a person may match now: at the desk it is
  /// chosen on the left, its invoices shown on the right.
  bool _matchable(StoredBankLine line) =>
      widget.canMatch &&
      line.isMoneyIn &&
      line.supplierMoney.refunds.isEmpty &&
      (line.status == BankLineStatus.open ||
          line.status == BankLineStatus.recorded);

  /// Reads the movements and the invoices again; the open review compares with them.
  Future<BankWorkList> _readAgain() {
    _changed();
    return ref.read(bankWorkListProvider(_statementId).future);
  }

  /// The review booked the movement [lineId]: the list is read again and the page says [said].
  void _settled(String lineId, String? said) {
    if (!mounted) return;
    _changed();
    if (said == null) return;
    AppSnack.success(context, said);
    unawaited(_carryOn(lineId));
  }

  /// A movement out partly used stays in hand until nothing is left of it: its review opens again.
  Future<void> _carryOn(String lineId) async {
    final fresh = await ref.read(bankWorkListProvider(_statementId).future);
    if (!mounted || !widget.canReconcile) return;
    final again = fresh.items.where((i) => i.line.id == lineId && (i.line.isPartlyMapped || i.line.supplierMoney.goesOn)).firstOrNull;
    if (again != null) await _decide(fresh, again);
  }

  Future<void> _decide(
    BankWorkList list,
    BankWorkItem item, {
    String? proposed,
    SupplierRefund? credit,
  }) async {
    final action = await askBankLineDecision(
      context,
      BankLineAsk(
        commands: ref.read(bankImportCommandsProvider),
        item: item,
        page: BankReviewPage(
          open: list.open,
          readAgain: _readAgain,
          onSettled: (said) => _settled(item.line.id, said),
          listBeside: widget.panes,
          answerWait: widget.answerWait,
        ),
        proposed: proposed,
        credit: credit,
        canMatch: widget.canMatch,
        names: ref.read(memberNamesProvider).value ?? const {}, // empty-ok: names are labels, never a figure
        bills: (workspaceId: widget.workspaceId, canRecordBill: widget.canRecordBill),
        recurring: RecurringCostFlow.allowed(ref),
      ),
    );
    if (action == null) return;
    if (!mounted) return;
    final supplier = item.line.supplierMoney;
    final saves = supplier.credits.isEmpty && supplier.refunds.isEmpty
        ? null
        : SavedTables(ref, const ['purchase_supplier_refunds']);
    final ok = await _guarded('bank line decision failed', action);
    await saves?.readAgain();
    if (!ok || !mounted) return;
    AppSnack.success(context, context.l10n.billingSaved);
    await _carryOn(item.line.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final work = ref.watch(bankWorkListProvider(_statementId));
    final onClose = widget.onClose;
    final height = onClose == null
        ? MediaQuery.sizeOf(context).height * _sheetHeightShare
        : null;
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.statement.account,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                HelpDot(l10n.bankPageMapTitle, anchor: MoneyHelpAnchor.moneyBankLines),
                if (onClose == null)
                  const SheetCloseButton(key: ValueKey('sheet-close'))
                else
                  IconButton(
                    key: const ValueKey('bank-lines-close'),
                    tooltip: l10n.bankPageBack,
                    icon: const Icon(Icons.close),
                    onPressed: onClose,
                  ),
              ],
            ),
            if (onClose != null) ...[
              Text(l10n.bankPageMapTitle, key: const ValueKey('bank-page-map'), style: Theme.of(context).textTheme.titleMedium),
              Text(l10n.bankPageMapHint, style: Theme.of(context).textTheme.bodySmall),
            ],
            // #3913 — the movements this version could not read, counted.
            UnreadableRowsNotice.area(bankLinesArea(widget.statement.id)),
            BankReconciliationButton(
              workspaceId: widget.workspaceId,
              statementId: widget.statement.id,
              title: l10n.bankReconTitle,
              errorText: l10n.bankStatementsLoadFailed,
              words: bankReconciliationWordsOf(l10n),
            ),
            Expanded(
              child: work.when(
                loading: () => const LoadingView(),
                error: (e, _) => ReadFailureBanner(
                  key: const ValueKey('bank-lines-failed'),
                  error: e,
                  onRetry: () => ref.invalidate(bankWorkListProvider(_statementId)),
                ),
                data: _list,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(BankWorkList list) {
    final batch = widget.canMatch
        ? list.sureBatch
        : const <BankWorkItem>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (batch.isNotEmpty) ...[
          FilledButton.icon(
            key: const ValueKey('bank-confirm-references'),
            onPressed: _busy ? null : () => _confirmAll(batch),
            icon: const Icon(Icons.done_all),
            label: Text(bankSureConfirmLabel(context, batch)),
          ),
          const FormGap(),
        ],
        Expanded(child: widget.panes ? _panes(list) : _lines(list)),
      ],
    );
  }

  /// #4053 — the movement chosen at the desk: the one the person chose, or
  /// on opening the first that can be matched.
  String? _chosenIn(BankWorkList list) =>
      _chosen ??
      list.items.where((i) => _matchable(i.line)).firstOrNull?.line.id;

  /// What the statement says about itself; nothing until the other statements are read.
  Widget _check(BankWorkList list) {
    final others = ref.watch(bankStatementsProvider(widget.workspaceId)).value;
    if (others == null) return const SizedBox.shrink();
    final statement = widget.statement;
    final accounts = ref.watch(bankAccountsProvider(widget.workspaceId)).value ?? const []; // empty-ok: other names of the account alone
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: BankStatementCheckNote(
        currency: statement.currency,
        check: BankStatementCheck.of(
          statement,
          [for (final i in list.items) i.line],
          others,
          sameAccount: accounts.where((a) => a.knownBy(statement.account)).firstOrNull?.knownBy,
        ),
      ),
    );
  }

  /// The movements, under what the statement says about itself.
  Widget _lines(BankWorkList list) {
    // Read here and not by its row: scrolled out of sight, the row would let the statements go.
    final check = _check(list);
    return ListView.builder(
      itemCount: list.items.length + 1,
      itemBuilder: (_, row) {
        if (row == 0) return check;
        final i = row - 1;
        // #5136 L3 -- the name of the customer a payment is, when the line names none.
        final names = ref.watch(memberNamesProvider).value ?? const <String, String>{}; // empty-ok: names are labels, never a figure
        final item = list.items[i];
        final open = !_busy && _actionable(item.line);
        return _LineTile(
          key: ValueKey('bank-line-${item.line.id}'),
          item: item,
          names: names,
          selected: widget.panes && item.line.id == _chosenIn(list),
          onTap: !open
              ? null
              : widget.panes && _matchable(item.line)
              ? () {
                  setState(() => _chosen = item.line.id);
                  // What a movement partly used paid already, and its undo, are in its breakdown.
                  if (item.line.allocations.isNotEmpty) unawaited(_decide(list, item));
                }
              : () => _decide(list, item),
        );
      },
    );
  }

  /// #3616 — two panes: the movements, and the open invoices of the one
  /// chosen, its suggestions first.
  Widget _panes(BankWorkList list) {
    final l10n = context.l10n;
    final chosen = _chosenIn(list);
    final item = list.items
        .where((i) => i.line.id == chosen && _matchable(i.line))
        .firstOrNull;
    final proposal = item == null ? null : BankSplitProposal.of(item.line, list.open).plan;
    final set = proposal?.parts ?? const <BankPlanPart>[];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _lines(list)),
        const VerticalDivider(width: 1),
        Expanded(
          child: item == null
              ? Center(child: Text(l10n.bankChooseMovement))
              : ListView(
                  key: const ValueKey('bank-candidates'),
                  children: [
                    BankMovementFacts(line: item.line),
                    // What a supplier owes, before any invoice: one click matches the movement.
                    for (final c in item.line.supplierMoney.credits)
                      BankSupplierRefundTile(
                        tileKey: ValueKey('bank-refund-credit-${c.creditId}'),
                        refund: c,
                        currency: item.line.currency,
                        onTap: _busy ? null : () => _decide(list, item, credit: c),
                      ),
                    // #5136 -- money in that pays no invoice: a customer's payment, a payout, set aside.
                    if (item.line.status == BankLineStatus.open)
                      ListTile(
                        key: const ValueKey('bank-other-end'),
                        leading: const Icon(Icons.more_horiz),
                        title: Text(l10n.bankChooseOtherEnd),
                        onTap: _busy ? null : () => _decide(list, item),
                      ),
                    // BK1 (#5213) -- the payments customers declared of its amount, before any invoice.
                    for (final p in item.line.declaredCandidates)
                      ListTile(
                        key: ValueKey('bank-candidate-declared-${p.id}'),
                        leading: const Icon(Icons.how_to_reg_outlined),
                        title: Text(p.payer),
                        subtitle: Text(context.l10n.bankMatchDeclaredHeading),
                        trailing: Text(appFormatOf(context).moneyIn(item.line.currency).formatMinor(p.amountCents)),
                        onTap: _busy ? null : () => _decide(list, item, proposed: bankDeclaredChoice(p.id)),
                      ),
                    if (set.length > 1)
                      ListTile(
                        key: const ValueKey('bank-candidate-set'),
                        leading: const Icon(Icons.auto_awesome_outlined),
                        title: Text(l10n.bankReviewSet(set.length, appFormatOf(context).moneyIn(item.line.currency).formatMinor(proposal!.appliedCents))),
                        subtitle: Text(set.map((p) => p.number).join(', ')),
                        onTap: _busy ? null : () => _decide(list, item),
                      ),
                    for (final i in bankInvoicesFor(item, list.open))
                      BankInvoiceTile(
                        rowKey: ValueKey('bank-candidate-${i.id}'),
                        line: item.line,
                        invoice: i,
                        onTap: _busy ? null : () => _decide(list, item, proposed: i.id),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({
    required this.item,
    required this.onTap,
    this.selected = false,
    this.names = const {},
    super.key,
  });

  final BankWorkItem item;
  final Map<String, String> names;

  /// Chosen on the left at the desk.
  final bool selected;

  /// Null when the movement waits for nobody, or for someone else.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final line = item.line;
    final money = appFormatOf(context).moneyIn(line.currency);
    final day = appFormatOf(context).dates(DateShape.date);
    final what = [
      // #5205 -- what the bank's label named the movement, as the preview said it.
      if (line.kind case final k?) bankLineKindLabel(l10n, k),
      ...BankMovementWords.of(line),
    ].join(' · ');
    final best = item.suggestions.firstOrNull;
    final status = best == null || !line.status.isOpen
        ? bankLineStatusLabel(l10n, line, names: names, money: money.formatMinor, date: day.format)
        : l10n.bankLineSuggested(
            best.invoice.number,
            bankMatchBasisLabel(l10n, best.basis),
          );
    return ListTile(
      key: ValueKey('bank-line-tile-${line.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(line.isMoneyIn ? Icons.south_west : Icons.north_east),
      title: Text(
        '${money.formatMinor(line.amountCents)} · ${day.format(line.valueDate)}',
      ),
      subtitle: Text(what.isEmpty ? status : '$what\n$status'),
      isThreeLine: what.isNotEmpty,
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
      selected: selected,
      onTap: onTap,
    );
  }
}
