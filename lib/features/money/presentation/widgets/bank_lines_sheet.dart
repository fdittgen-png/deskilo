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
import '../../domain/bank/bank_statement_check.dart';
import '../../providers/bank_statement_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart' show memberNamesProvider;
import '../bank_reconciliation_words.dart';
import 'bank_batch_dialog.dart';
import 'bank_candidates_pane.dart';
import 'bank_line_decisions.dart';
import 'bank_line_rights.dart';
import 'bank_line_tile.dart';
import 'bank_reconciliation_button.dart';
import 'bank_review_sending.dart';
import 'bank_statement_check_note.dart';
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
    this.toDoFirst = false,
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

  /// Whether the movements still to do stand first and the settled ones after them, not in the order of the bank.
  final bool toDoFirst;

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

  BankLineRights get _rights => BankLineRights(canMatch: widget.canMatch, canReconcile: widget.canReconcile);

  /// #3616 — the movement chosen on the left, at the desk.
  String? _chosen;

  String get _statementId => widget.statement.id;

  /// Reads again what a movement has become, and the invoices it may have settled.
  void _changed() {
    unawaited(savedTo(ref, const ['bank_statement_lines']));
    ref
      ..invalidate(invoiceMatchesProvider)
      ..invalidate(invoicesProvider);
  }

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
    final again = fresh.items.where((i) => i.line.id == lineId && (i.line.isPartlyMapped || i.line.supplierMoney.goesOn || i.line.tillMoney.goesOn)).firstOrNull;
    if (again != null) await _decide(fresh, again);
  }

  /// Asks what becomes of [item] and writes it. Beside the movement at the desk the person chose an invoice ([proposed]),
  /// other [money] (a supplier's credit, the cash of a till, its card sales) or the [ends] that are no invoice; [repeats]: the end of an equal movement last time.
  Future<void> _decide(
    BankWorkList list,
    BankWorkItem item, {
    String? proposed,
    ({SupplierRefund? credit, TillDeposit? deposit, bool cards, bool recorded})? money,
    bool repeats = false,
    bool ends = false,
  }) async {
    final last = ref.read(bankLastTimeProvider(_statementId)).value?[item.line.id];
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
        credit: money?.credit,
        deposit: money?.deposit,
        ends: ends,
        cards: money?.cards ?? false,
        recorded: money?.recorded ?? false,
        canMatch: widget.canMatch,
        names: ref.read(memberNamesProvider).value ?? const {}, // empty-ok: names are labels, never a figure
        bills: (workspaceId: widget.workspaceId, canRecordBill: widget.canRecordBill),
        recurring: RecurringCostFlow.allowed(ref),
        before: last == null ? null : (last: last, pressed: repeats),
      ),
    );
    if (action == null) return;
    if (!mounted) return;
    final supplier = item.line.supplierMoney;
    final till = item.line.tillMoney;
    final changed = [
      if (supplier.credits.isNotEmpty || supplier.refunds.isNotEmpty) 'purchase_supplier_refunds',
      if (till.candidates.isNotEmpty || till.carries) 'till_deposit_matches',
    ];
    final saves = changed.isEmpty ? null : SavedTables(ref, changed);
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
      list.items.where((i) => _rights.matchable(i.line)).firstOrNull?.line.id;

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
          sameAccount: sameBankAccount(accounts, statement.account),
        ),
      ),
    );
  }

  /// The movements, under what the statement says about itself.
  Widget _lines(BankWorkList list) {
    // Read here and not by its row: scrolled out of sight, the row would let the statements go.
    final check = _check(list);
    final last = ref.watch(bankLastTimeProvider(_statementId)).value ?? const <String, BankLastTime>{}; // empty-ok: without the offer the movement is decided as before
    // #5136 L3 -- the name of the customer a payment is, when the line names none.
    final names = ref.watch(memberNamesProvider).value ?? const <String, String>{}; // empty-ok: names are labels, never a figure
    // What waits for an answer stands first and together: in the order of the bank it would be lost among the others.
    final waiting = [for (final i in list.items) if (i.line.booked.toClarify != null) i];
    final others = [for (final i in list.items) if (i.line.booked.toClarify == null) i];
    // Nothing is hidden: a movement just settled goes down to the settled ones and can still be opened and undone.
    final settled = widget.toDoFirst ? [for (final i in others) if (!i.line.isToDo) i] : const <BankWorkItem>[];
    final heading = Theme.of(context).textTheme.titleSmall;
    final rows = [
      check,
      if (widget.toDoFirst)
        Text(
          context.l10n.bankStatementCounts(list.items.length, list.items.where((i) => i.line.isToDo).length),
          key: const ValueKey('bank-lines-counts'),
          style: heading,
        ),
      if (waiting.isNotEmpty) ...[
        BankToClarifyHeading([for (final i in waiting) i.line]),
        for (final i in waiting) _tile(list, i, names: names, last: last[i.line.id]),
        const Divider(),
      ],
      for (final i in others)
        if (!widget.toDoFirst || i.line.isToDo) _tile(list, i, names: names, last: last[i.line.id]),
      if (settled.isNotEmpty) ...[
        const Divider(),
        Text(context.l10n.bankLinesDone(settled.length), key: const ValueKey('bank-lines-done'), style: heading),
        for (final i in settled) _tile(list, i, names: names, last: last[i.line.id]),
      ],
    ];
    return ListView.builder(itemCount: rows.length, itemBuilder: (_, row) => rows[row]);
  }

  /// The movement [item] as a row; [last] is what an equal one ended as last time.
  Widget _tile(BankWorkList list, BankWorkItem item, {required Map<String, String> names, required BankLastTime? last}) {
    final mine = _rights.actionable(item.line);
    final open = !_busy && mine;
    return BankLineTile(
      key: ValueKey('bank-line-${item.line.id}'),
      item: item,
      names: names,
      selected: widget.panes && item.line.id == _chosenIn(list),
      last: mine ? last : null,
      onRepeat: open ? () => _decide(list, item, repeats: true) : null,
      onTap: !open
          ? null
          : widget.panes && _rights.matchable(item.line)
          ? () {
              setState(() => _chosen = item.line.id);
              // What a movement partly used carries already, and its undo, are in its breakdown.
              if (item.line.allocations.isNotEmpty || item.line.booked.entries.isNotEmpty) unawaited(_decide(list, item));
            }
          : () => _decide(list, item),
    );
  }

  /// #3616 — two panes: the movements, and the open invoices of the one
  /// chosen, its suggestions first.
  Widget _panes(BankWorkList list) {
    final l10n = context.l10n;
    final chosen = _chosenIn(list);
    final item = list.items
        .where((i) => i.line.id == chosen && _rights.matchable(i.line))
        .firstOrNull;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _lines(list)),
        const VerticalDivider(width: 1),
        Expanded(
          child: item == null
              ? Center(child: Text(l10n.bankChooseMovement))
              : BankCandidatesPane(
                  item: item,
                  open: list.open,
                  onDecide: _busy ? null : ({proposed, credit, deposit, ends = false, cards = false, recorded = false}) =>
                          _decide(list, item, proposed: proposed, money: (credit: credit, deposit: deposit, cards: cards, recorded: recorded), ends: ends),
                ),
        ),
      ],
    );
  }
}
