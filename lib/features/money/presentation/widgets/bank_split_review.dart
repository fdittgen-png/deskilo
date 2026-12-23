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

import '../../../../core/codes/dk_code.dart';
import '../../../../core/data/server_error.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/format/cents.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../application/bank_import_commands.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_split_plan.dart';
import '../../domain/bank/bank_split_proposal.dart';
import 'bank_invoice_list.dart';

part 'bank_split_review_parts.dart';

/// What money in becomes when it settles no invoice: a customer's payment with no invoice yet, a provider's payout
/// arrived, or set aside.
enum BankOtherEnd { payment, payout, setAside }

/// What the page asks next when the person chose no invoice: the [other] end, or the [declared] payment it is.
typedef BankReviewNext = ({BankOtherEnd? other, DeclaredPayment? declared});

/// The choice of the declared payment [id], as the page proposes it.
String bankDeclaredChoice(String id) => 'declared:$id';

/// How long the review waits for an answer before it says that none came.
const Duration bankAnswerWait = Duration(seconds: 15);

/// What the review needs of the page it opens over.
class BankReviewPage {
  const BankReviewPage({
    required this.open,
    required this.readAgain,
    required this.onSettled,
    this.listBeside = false,
    this.answerWait = bankAnswerWait,
  });

  /// The open invoices the page read.
  final List<OpenInvoice> open;

  /// Reads the movements and the invoices again.
  final Future<BankWorkList> Function() readAgain;

  /// Told once the movement is booked, with the sentence the page says; null when the review was left before.
  final void Function(String? said) onSettled;

  /// The page shows the invoices beside the movement: changing the invoice goes back there.
  final bool listBeside;
  final Duration answerWait;
}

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

/// What becomes of more money than the one invoice owes.
enum _Rest { credit, creditNote, forced }

/// Where the sending stands: nothing sent, waiting, or waiting for longer than it should take.
enum _Sending { no, yes, unanswered }

class _BankSplitReviewState extends State<_BankSplitReview> {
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
  _Rest _rest = _Rest.credit;
  bool _keepsCredit = true;
  String? _noteError;

  _Sending _sending = _Sending.no;
  Timer? _patience;
  String? _problem;
  bool _stale = false;
  bool _failedBefore = false;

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
    _patience?.cancel();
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

  /// Redraws after [change], for the parts of the page drawn in the other file.
  void _update(VoidCallback change) => setState(change);

  /// Shows [step]; the review takes the focus.
  void _go(_Step step) {
    setState(() {
      _step = step;
      _problem = null;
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
    _rest = _Rest.credit;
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
  bool get _resolves => _mayResolve && _rest != _Rest.credit;

  bool get _ready => _plan.isReady && (_plan.unallocatedCents == 0 || _mayResolve || _keepsCredit);

  /// Books the plan. [BankImportCommands] keeps the request id of a split until it is answered, so the same plan sent
  /// again is booked once; the other two ways have none, so the movement is read before they are sent again.
  Future<void> _book() async {
    if (!_resolves) {
      await widget.commands.allocate(_line, parts: _plan.splitParts);
      return;
    }
    if (_failedBefore && await _isBooked()) return;
    final part = _plan.parts.single;
    await widget.commands.confirm(
      _line,
      invoiceId: part.invoiceId,
      dueCents: part.openCents,
      overResolution: _rest == _Rest.forced ? MatchResolution.overForced : MatchResolution.overCreditNote,
      note: _note.text,
    );
  }

  Future<void> _send() async {
    if (_sending != _Sending.no) return;
    if (_resolves && _rest == _Rest.forced && _note.text.trim().isEmpty) {
      return setState(() => _noteError = context.l10n.invoiceMatchNoteRequired);
    }
    _wait();
    final problem = await _guard('bank split failed', _book);
    if (!mounted) return widget.page.onSettled(null);
    problem == null ? _settled() : _failed(problem);
  }

  /// Says that something is sent, and after a while that no answer came.
  void _wait() {
    setState(() {
      _sending = _Sending.yes;
      _problem = null;
      _noteError = null;
    });
    _patience?.cancel();
    _patience = Timer(widget.page.answerWait, () => setState(() => _sending = _Sending.unanswered));
  }

  /// Runs [action]; what went wrong in words, null when nothing did. A due amount that changed is marked.
  Future<String?> _guard(String message, Future<void> Function() action) {
    final l10n = context.l10n;
    return guardSave(
      domain: 'money',
      message: message,
      action: action,
      problem: (e) {
        _stale = serverErrorCode(e) == DkCode.dk409;
        return _stale
            ? l10n.bankReviewStale
            : l10n.bankReviewNotSaved(guardedFailureText(l10n, e, otherwise: causeUnknown(l10n, l10n.bankMatchFailed)));
      },
    );
  }

  void _failed(String problem) {
    _patience?.cancel();
    setState(() {
      _sending = _Sending.no;
      _failedBefore = true;
      _problem = problem;
    });
  }

  /// Closes the task and lets the page say what was booked.
  void _settled() {
    final said = _settledText();
    _patience?.cancel();
    // A late answer may come after the movement was read again and the task closed.
    if (_closed) return;
    _closed = true;
    Navigator.of(context).pop();
    widget.page.onSettled(said);
  }

  bool _closed = false;

  /// The movement as it is now.
  Future<BankWorkItem?> _now() async {
    final work = await widget.page.readAgain();
    _open = work.open;
    return work.items.where((i) => i.line.id == _line.id).firstOrNull;
  }

  /// Whether the movement, read again, pays every invoice of the plan.
  Future<bool> _isBooked() async {
    final now = (await _now())?.line;
    if (now == null) return false;
    int paid(StoredBankLine line, String id) =>
        line.allocations.where((a) => a.invoiceId == id).fold(0, (sum, a) => sum + a.amountCents);
    return _plan.parts.every((p) => paid(now, p.invoiceId) >= paid(_line, p.invoiceId) + p.appliedCents);
  }

  /// Reads the movement again after a silence and says what it found.
  Future<void> _check() async {
    final nothing = context.l10n.bankReviewNotThere;
    var booked = false;
    setState(() => _sending = _Sending.yes);
    final problem = await _guard('bank split check failed', () async => booked = await _isBooked());
    if (!mounted || _closed) return;
    booked ? _settled() : _failed(problem ?? nothing);
  }

  /// Starts the review again with the amounts of now; what is no longer open leaves it.
  Future<void> _again() async {
    _wait();
    BankWorkItem? now;
    final problem = await _guard('bank review reload failed', () async => now = await _now());
    if (!mounted) return;
    final item = now;
    if (problem != null || item == null) return _failed(problem ?? context.l10n.bankReviewNotThere);
    _patience?.cancel();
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
    _stale = false;
    _sending = _Sending.no;
    _go(_plan.parts.isEmpty ? _Step.list : _Step.review);
  }

  @override
  Widget build(BuildContext context) => switch (_step) {
    _Step.list || _Step.add => _buildList(context),
    _Step.customers => _buildCustomers(context),
    _Step.review => _buildReview(context),
  };
}
