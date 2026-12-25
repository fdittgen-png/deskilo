// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The review of a movement in: the invoice is chosen once, then the person
// reads what each invoice takes and what is left, and confirms. It is sent
// from here, so a failure leaves everything as it was typed. What settles no
// invoice (a declared payment, a payout, a customer's payment, set aside) is
// answered to the page, which asks for the rest.
import 'dart:async';
import 'dart:math' as math;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/bank_import_commands.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_split_plan.dart';
import '../../domain/bank/bank_split_proposal.dart';
import 'bank_invoice_list.dart';
import 'bank_review_sending.dart';
import 'bank_split_review_parts.dart';
import 'bank_spread_parts.dart';

/// What the page asks next when the person chose no invoice: the [other] end, or the [declared] payment it is.
typedef BankReviewNext = ({BankOtherEnd? other, DeclaredPayment? declared});

/// The choice of the declared payment [id], as the page proposes it.
String bankDeclaredChoice(String id) => 'declared:$id';

/// Opens the review of [item] as a task. It starts with [proposed] (an invoice, or a declared payment), else with the
/// only declared payment or the invoices that add up exactly, else with the list. [offerOthers] offers the ends that
/// settle no invoice. Null when the person left, or when the review booked the movement itself.
Future<BankReviewNext?> showBankSplitReview(
  BuildContext context, {
  required BankWorkItem item,
  required BankImportCommands commands,
  required BankReviewPage page,
  String? proposed,
  bool offerOthers = false,
}) => showTask<BankReviewNext>(
  context,
  size: TaskSize.standard,
  builder: (_) => _BankSplitReview(item: item, commands: commands, page: page, proposed: proposed, offerOthers: offerOthers),
);

class _BankSplitReview extends StatefulWidget {
  const _BankSplitReview({
    required this.item,
    required this.commands,
    required this.page,
    required this.proposed,
    required this.offerOthers,
  });

  final BankWorkItem item;
  final BankImportCommands commands;
  final BankReviewPage page;
  final String? proposed;
  final bool offerOthers;

  @override
  State<_BankSplitReview> createState() => _BankSplitReviewState();
}

/// What the task shows: the invoices, the customers, the review, or the invoices that can join it.
enum _Step { list, customers, review, add }

class _BankSplitReviewState extends State<_BankSplitReview> with BankReviewSending<_BankSplitReview> {
  late BankWorkItem _item = widget.item;
  late List<OpenInvoice> _open = widget.page.open;
  late BankSplitPlan _plan;
  late _Step _step;
  DeclaredPayment? _declared;

  /// The customer whose invoices alone are listed, once one was chosen.
  String? _customer;

  final _amounts = <String, TextEditingController>{};
  final _note = TextEditingController();
  final _focus = FocusNode(debugLabel: 'bank-review');

  /// The part whose amount was typed last: it carries the error when all together take too much.
  String? _edited;

  /// What becomes of money no invoice takes; null when the person took the tick off and chose nothing else.
  BankRest? _rest = BankRest.credit;
  String? _noteError;

  @override
  BankReviewPage get page => widget.page;

  StoredBankLine get _line => _item.line;

  @override
  void initState() {
    super.initState();
    final declared = _line.declaredCandidates;
    final proposed = widget.proposed;
    _plan = BankSplitPlan.of(_line);
    final chosen = _open.where((i) => i.id == proposed).firstOrNull;
    if (chosen != null) {
      _plan = _plan.add(chosen);
    } else if (proposed != null || declared.length == 1) {
      _declared = declared.where((p) => proposed == null || bankDeclaredChoice(p.id) == proposed).firstOrNull;
    } else if (declared.isEmpty) {
      _plan = BankSplitProposal.of(_line, _open).plan;
    }
    _step = _plan.parts.isEmpty && _declared == null ? _Step.list : _Step.review;
    if (_step == _Step.review) _focusReview();
  }

  @override
  void dispose() {
    for (final c in [..._amounts.values, _note]) {
      c.dispose();
    }
    _focus.dispose();
    super.dispose();
  }

  /// The review takes the focus once it is drawn, so a screen reader and the keyboard start there.
  void _focusReview() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _focus.requestFocus();
  });

  /// Shows [step]; the review takes the focus.
  void _go(_Step step) {
    setState(() {
      _step = step;
      problem = null;
      _noteError = null;
    });
    if (step == _Step.review) _focusReview();
  }

  /// Puts [invoice] into the plan and shows the review.
  void _choose(OpenInvoice invoice) {
    _declared = null;
    _plan = _plan.add(invoice);
    _go(_Step.review);
  }

  /// Back to the invoices with nothing chosen: beside the movement at the desk, else in this task.
  void _changeInvoice() {
    if (widget.page.listBeside) return Navigator.of(context).pop();
    _clear();
    _go(_Step.list);
  }

  /// Another customer starts from nothing.
  void _changeCustomer() {
    _clear();
    _go(_Step.customers);
  }

  void _clear() {
    _plan = _plan.cleared();
    _declared = null;
    _customer = null;
    _rest = BankRest.credit;
    _forgetAmounts();
  }

  /// Drops what was typed. The fields leave the page first, then their controllers are disposed.
  void _forgetAmounts() {
    final old = _amounts.values.toList();
    _amounts.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in old) {
        c.dispose();
      }
    });
  }

  /// The one invoice is paid whole by a movement nothing was taken of: only then may the rest be given back or the
  /// match be forced.
  bool get _mayResolve =>
      _plan.parts.length == 1 &&
      _plan.parts.single.stillDueCents == 0 &&
      _plan.unallocatedCents > 0 &&
      _line.allocations.isEmpty &&
      _plan.freeCents == _line.amountCents;

  /// The rest goes another way than staying as credit.
  bool get _resolves => _mayResolve && _rest != null && _rest != BankRest.credit;

  bool get _ready => _plan.isReady && (_plan.unallocatedCents == 0 || _plan.restStaysFree || _rest != null);

  /// Books the plan. [BankImportCommands] keeps the request id of a split until it is answered, so the same plan sent
  /// again is booked once; the other two ways have none, so the movement is read before they are sent again.
  @override
  Future<BankLineStatus?> book() async {
    if (!_resolves) return widget.commands.allocate(_line, parts: _plan.splitParts);
    if (failedBefore) {
      if (await bookedStatus() case final found?) return found;
    }
    final part = _plan.parts.single;
    return widget.commands.confirm(
      _line,
      invoiceId: part.invoiceId,
      dueCents: part.openCents,
      overResolution: _rest == BankRest.forced ? MatchResolution.overForced : MatchResolution.overCreditNote,
      note: _note.text,
    );
  }

  /// The invoices, what they still owe, and what stays credit. A plan that waits for its approval settled nothing yet,
  /// so only that is said.
  @override
  String bookedText({required bool waits}) {
    final l10n = context.l10n;
    final numbers = _plan.parts.map((p) => p.number).join(', ');
    if (waits) return l10n.bankLineAllocatedPending('$numbers, ${_amount(_plan.appliedCents)}');
    final due = _plan.parts.fold(0, (sum, p) => sum + p.stillDueCents);
    return [
      if (due > 0) l10n.bankReviewPays(numbers, _amount(due)) else l10n.bankReviewSettles(numbers),
      if (_plan.restStaysFree)
        l10n.bankSpreadStillFree(_amount(_plan.unallocatedCents))
      else if (_plan.unallocatedCents > 0 && !_resolves)
        l10n.bankReviewCreditLeft(_amount(_plan.unallocatedCents)),
    ].join(', ');
  }

  /// Sends the plan; a forced match needs its note first.
  void _confirm() {
    final missing = _resolves && _rest == BankRest.forced && _note.text.trim().isEmpty;
    setState(() => _noteError = missing ? context.l10n.invoiceMatchNoteRequired : null);
    if (!missing) unawaited(send());
  }

  /// The movement as it is now.
  Future<BankWorkItem?> _now() async {
    final work = await widget.page.readAgain();
    _open = work.open;
    return work.items.where((i) => i.line.id == _line.id).firstOrNull;
  }

  /// Where the movement, read again, stands when it pays every invoice of the plan; a part that waits for its approval
  /// counts, for it was sent.
  @override
  Future<BankLineStatus?> bookedStatus() async {
    final now = (await _now())?.line;
    if (now == null) return null;
    final parts = _plan.parts;
    // An older server lists no parts: there the movement names the one invoice it was matched with.
    if (now.allocations.isEmpty) {
      final matched = now.status == BankLineStatus.matched || now.status == BankLineStatus.pending;
      return matched && parts.length == 1 && now.invoiceId == parts.single.invoiceId ? now.status : null;
    }
    int paid(StoredBankLine line, String id) =>
        line.allocations.where((a) => a.invoiceId == id).fold(0, (sum, a) => sum + a.amountCents);
    if (!parts.every((p) => paid(now, p.invoiceId) >= paid(_line, p.invoiceId) + p.appliedCents)) return null;
    final waits = now.allocations.any((a) => a.pending && parts.any((p) => p.invoiceId == a.invoiceId));
    return waits ? BankLineStatus.pending : now.status;
  }

  /// Starts the review again with the amounts of now; what is no longer open leaves it.
  Future<void> _again() async {
    startWaiting();
    BankWorkItem? now;
    final failure = await guarded('bank review reload failed', () async => now = await _now());
    if (!mounted) return;
    final item = now;
    if (failure != null || item == null) return failed(failure ?? context.l10n.bankReviewNotThere);
    final before = _plan.parts;
    _item = item;
    _plan = BankSplitPlan.of(item.line);
    for (final p in before) {
      final invoice = _open.where((i) => i.id == p.invoiceId).firstOrNull;
      if (invoice == null) continue;
      // An invoice that was to be paid whole still is; a typed part stays as far as it fits.
      _plan = _plan.add(invoice, amountCents: p.stillDueCents == 0 ? null : math.min(p.appliedCents, invoice.dueCents));
    }
    _forgetAmounts();
    stopWaiting();
    _go(_plan.parts.isEmpty ? _Step.list : _Step.review);
  }

  /// Takes the typed amount of the invoice [id]; it carries the error when all together take too much.
  void _type(String id, int cents) => setState(() {
    TaskSession.maybeOf(context)?.markChanged();
    _edited = id;
    _plan = _plan.withAmount(id, cents);
  });

  void _remove(String id) => setState(() {
    _plan = _plan.remove(id);
    _forgetAmounts();
  });

  String _amount(int cents) => appFormatOf(context).moneyIn(_line.currency).formatMinor(cents);

  /// The day the customer said they paid, and how many invoices that settled.
  String _declaredDetail(DeclaredPayment p) {
    final day = appFormatOf(context).dates(DateShape.date);
    return context.l10n.bankMatchDeclaredLine(p.paidOn == null ? '' : day.format(p.paidOn!), p.invoiceNumbers.length);
  }

  @override
  Widget build(BuildContext context) => switch (_step) {
    _Step.list || _Step.add => _buildList(context),
    _Step.customers => TaskChoice(
      key: ValueKey(_step),
      title: context.l10n.bankReviewChangeCustomer,
      content: BankCustomerChoice(
        groups: addableInvoices(_plan, _open),
        onChosen: (id) {
          _customer = id;
          _go(_Step.list);
        },
      ),
      actions: [_cancelButton()],
    ),
    _Step.review => _buildReview(context),
  };

  Widget _cancelButton() => TextButton(
    key: const ValueKey('bank-match-cancel'),
    onPressed: () => Navigator.of(context).maybePop(),
    child: Text(context.l10n.commonCancel),
  );

  /// The ends that settle no invoice, where the page offers them.
  List<Widget> _otherEnds() => [
    if (widget.offerOthers)
      BankOtherEnds(
        payout: _line.payoutCandidates.isNotEmpty,
        onChosen: sending != BankSending.no
            ? null
            : (other) => Navigator.of(context).pop<BankReviewNext>((other: other, declared: null)),
      ),
  ];

  /// The invoices to choose from; as a further step those that can join the plan.
  Widget _buildList(BuildContext context) {
    final l10n = context.l10n;
    final adds = _step == _Step.add;
    return TaskChoice(
      key: ValueKey(_step),
      title: adds ? l10n.bankReviewAdd : l10n.bankMatchTitle(_amount(_plan.freeCents)),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BankMovementFacts(line: _line),
          const FormGap.small(),
          // A payment the customer declared goes before any invoice.
          if (!adds && _customer == null && _line.declaredCandidates.isNotEmpty) ...[
            Text(l10n.bankMatchDeclaredHeading, key: const ValueKey('bank-match-declared-heading'), style: Theme.of(context).textTheme.titleSmall),
            for (final p in _line.declaredCandidates)
              ListTile(
                key: ValueKey('bank-match-declared-${p.id}'),
                title: Text('${p.payer} · ${_amount(p.amountCents)}'),
                subtitle: Text(_declaredDetail(p)),
                onTap: () {
                  _declared = p;
                  _go(_Step.review);
                },
              ),
          ],
          if (!adds) Text(l10n.bankMatchPick, style: Theme.of(context).textTheme.bodySmall),
          BankInvoiceSearch(
            line: _line,
            plan: _plan,
            open: [
              for (final i in bankInvoicesFor(_item, _open))
                if (adds || _customer == null || i.memberId == _customer) i,
            ],
            onChosen: _choose,
          ),
          if (!adds) ..._otherEnds(),
        ],
      ),
      actions: [
        if (adds)
          TextButton(key: const ValueKey('bank-review-back'), onPressed: () => _go(_Step.review), child: Text(l10n.bankReviewBack))
        else
          _cancelButton(),
      ],
    );
  }

  Widget _buildReview(BuildContext context) {
    final l10n = context.l10n;
    final idle = sending == BankSending.no;
    final declared = _declared;
    return TaskChoice(
      key: ValueKey(_step),
      title: l10n.bankSplitReviewTitle,
      content: Focus(
        focusNode: _focus,
        child: Column(
          key: const ValueKey('bank-review'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BankMovementFacts(line: _line),
            const FormGap.small(),
            if (declared != null) ...[
              Text(l10n.bankMatchDeclaredHeading, style: Theme.of(context).textTheme.titleSmall),
              Text('${declared.payer} · ${_amount(declared.amountCents)}', key: ValueKey('bank-review-declared-${declared.id}')),
              Text(_declaredDetail(declared)),
            ] else
              ..._planParts(enabled: idle),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                if (declared == null && addableInvoices(_plan, _open).isNotEmpty)
                  TextButton(key: const ValueKey('bank-review-add'), onPressed: idle ? () => _go(_Step.add) : null, child: Text(l10n.bankReviewAdd)),
                TextButton(key: const ValueKey('bank-review-change-invoice'), onPressed: idle ? _changeInvoice : null, child: Text(l10n.bankReviewChangeInvoice)),
                if (!_plan.hasSeveralCustomers)
                  TextButton(key: const ValueKey('bank-review-change-customer'), onPressed: idle ? _changeCustomer : null, child: Text(l10n.bankReviewChangeCustomer)),
              ],
            ),
            ..._otherEnds(),
            ...sendingNotes(),
          ],
        ),
      ),
      actions: [_cancelButton(), _mainButton()],
    );
  }

  /// The invoices of the plan with their amounts, the sum, and what becomes of the rest.
  List<Widget> _planParts({required bool enabled}) {
    final l10n = context.l10n;
    final parts = _plan.parts;
    if (parts.isEmpty) return const [];
    final last = parts.any((p) => p.invoiceId == _edited) ? _edited : parts.last.invoiceId;
    return [
      BankSpreadHead(line: _line, plan: _plan),
      for (final p in _plan.byCustomer)
        BankPlanPartEditor(
          key: ValueKey('bank-review-part-${p.invoiceId}'),
          part: p,
          currency: _line.currency,
          controller: _amounts.putIfAbsent(
            p.invoiceId,
            () => TextEditingController(text: bankPlanAmountText(context, p.appliedCents, _line.currency)),
          ),
          enabled: enabled,
          takesTooMuch: _plan.exceedsFree && p.invoiceId == last,
          onAmount: (cents) => _type(p.invoiceId, cents),
          onRemove: parts.length > 1 ? () => _remove(p.invoiceId) : null,
        ),
      Text(
        l10n.bankReviewTotals(_amount(_plan.appliedCents), _amount(math.max(0, _plan.unallocatedCents))),
        key: const ValueKey('bank-review-totals'),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      if (parts.length == 1 && parts.single.stillDueCents > 0)
        Text(l10n.bankReviewRestOpen(_amount(parts.single.stillDueCents)), key: const ValueKey('bank-review-rest-open')),
      BankSpreadFoot(
        line: _line,
        plan: _plan,
        onTakeBack: enabled ? () => Navigator.of(context).pop<BankReviewNext>((other: BankOtherEnd.takeBack, declared: null)) : null,
      ),
      if (_plan.unallocatedCents > 0 && !_plan.restStaysFree && !_plan.isOfAnother)
        BankRestChoice(
          key: const ValueKey('bank-review-rest'),
          restText: _amount(_plan.unallocatedCents),
          rest: _rest,
          mayResolve: _mayResolve,
          enabled: enabled,
          note: _note,
          noteError: _noteError,
          onChanged: (rest) => setState(() => _rest = rest),
        ),
    ];
  }

  /// The one next act: the payment the customer declared, the review again, or the plan confirmed by its name.
  Widget _mainButton() {
    final l10n = context.l10n;
    final (String label, VoidCallback? act) = switch (_declared) {
      final declared? => (
        l10n.bankMatchConfirm,
        () => Navigator.of(context).pop<BankReviewNext>((other: null, declared: declared)),
      ),
      null when dueChanged => (l10n.bankReviewAgain, _again),
      null => (_confirmLabel(), _ready ? _confirm : null),
    };
    return sendingButton(key: 'bank-match-confirm', label: label, act: act);
  }

  String _confirmLabel() {
    final applied = _amount(_plan.appliedCents);
    return _plan.parts.length == 1 && _plan.parts.single.stillDueCents > 0
        ? context.l10n.bankReviewConfirmPartial(applied)
        : context.l10n.bankReviewConfirm(_plan.parts.length, applied);
  }
}
