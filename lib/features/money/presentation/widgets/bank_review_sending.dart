// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a review of a bank movement sends what was decided, in both directions:
// it stays open while it waits, says what went wrong, and offers to send the
// same decision again or to look whether it arrived.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/failure/problem_report.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/kit/progress_mark.dart';
import '../../application/bank_import_commands.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';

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

/// Where the sending stands: nothing sent, waiting, or waiting for longer than it should take.
enum BankSending { no, yes, unanswered }

/// Sends the decision of a review and keeps the task open until it is booked. The review says what is sent ([book]),
/// how to find it again ([bookedStatus]) and what the page says after it ([bookedText]).
mixin BankReviewSending<W extends StatefulWidget> on State<W> {
  BankSending sending = BankSending.no;

  /// What went wrong, in words; null when nothing did.
  String? problem;

  /// The amount the person saw is no longer the one of now.
  bool dueChanged = false;

  /// A sending failed before: what has no request id is looked up before it is sent again.
  bool failedBefore = false;

  Timer? _patience;
  bool _closed = false;

  BankReviewPage get page;

  /// Sends the decision and answers where the movement stands; null when nothing was sent.
  Future<BankLineStatus?> book();

  /// Reads the movement again: where it stands when it holds the decision, null when it does not.
  Future<BankLineStatus?> bookedStatus();

  /// What the page says once it is booked; [waits] when it still needs an approval.
  String bookedText({required bool waits});

  @override
  void dispose() {
    _patience?.cancel();
    super.dispose();
  }

  /// Sends the decision once; a second tap while it waits does nothing.
  Future<void> send() async {
    if (sending != BankSending.no) return;
    startWaiting();
    BankLineStatus? status;
    final failure = await guarded('bank review not saved', () async {
      // No status is also the answer of a newer server with a word this version does not know: the movement tells.
      status = await book() ?? await bookedStatus();
    });
    if (!mounted) return page.onSettled(null);
    if (failure != null) return failed(failure);
    final booked = status;
    if (booked == null) return failed(_notSaved(null));
    _settled(booked);
  }

  /// Says that something is sent, and after a while that no answer came.
  void startWaiting() {
    setState(() {
      sending = BankSending.yes;
      problem = null;
    });
    _patience?.cancel();
    _patience = Timer(page.answerWait, () => setState(() => sending = BankSending.unanswered));
  }

  /// Nothing is awaited any more; the caller redraws.
  void stopWaiting() {
    _patience?.cancel();
    sending = BankSending.no;
    dueChanged = false;
  }

  /// Runs [action]; what went wrong in words, null when nothing did. A due amount that changed is marked.
  Future<String?> guarded(String message, Future<void> Function() action) => guardSave(
    domain: 'money',
    message: message,
    action: action,
    problem: (e) {
      dueChanged = bankDueChanged(e);
      return dueChanged ? context.l10n.bankReviewStale : _notSaved(e);
    },
  );

  /// 'Not saved', with the cause when [error] names one.
  String _notSaved(Object? error) {
    final l10n = context.l10n;
    final unknown = causeUnknown(l10n, l10n.bankMatchFailed);
    return l10n.bankReviewNotSaved(error == null ? unknown : guardedFailureText(l10n, error, otherwise: unknown));
  }

  /// Keeps the review as it is and says [words].
  void failed(String words) {
    _patience?.cancel();
    setState(() {
      sending = BankSending.no;
      failedBefore = true;
      problem = words;
    });
  }

  /// Closes the task and lets the page say what was booked, or what waits for an approval.
  void _settled(BankLineStatus status) {
    // A late answer may come after the movement was read again and the task closed.
    if (_closed) return;
    _patience?.cancel();
    _closed = true;
    final said = bookedText(waits: status == BankLineStatus.pending);
    Navigator.of(context).pop();
    page.onSettled(said);
  }

  /// Reads the movement again after a silence and says what it found.
  Future<void> _check() async {
    final nothing = context.l10n.bankReviewNotThere;
    BankLineStatus? found;
    // The check may stay without an answer too: then it is offered again.
    startWaiting();
    final failure = await guarded('bank review check failed', () async => found = await bookedStatus());
    if (!mounted || _closed) return;
    final status = found;
    status == null ? failed(failure ?? nothing) : _settled(status);
  }

  /// That no answer came yet, and what went wrong.
  List<Widget> sendingNotes() => [
    if (sending == BankSending.unanswered) Text(context.l10n.bankReviewNoAnswer, key: const ValueKey('bank-review-silent')),
    if (problem case final said?)
      Semantics(
        liveRegion: true,
        child: Text(said, key: const ValueKey('bank-review-problem'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ),
  ];

  /// The one next act: [act] by its [label], the wait, the check after a silence, or the same act tried again, named by
  /// [retry] when "Try again" would not say what is left to do.
  Widget sendingButton({required String key, required String label, required VoidCallback? act, String? retry}) {
    final l10n = context.l10n;
    final waits = sending == BankSending.yes;
    final retries = problem != null && !dueChanged;
    final said = sending == BankSending.unanswered ? l10n.invoiceMonthCheckAgain : (retries && !waits ? retry ?? l10n.commonRetry : label);
    return FilledButton(
      key: ValueKey(key),
      onPressed: switch (sending) {
        BankSending.unanswered => _check,
        BankSending.yes => null,
        BankSending.no => act,
      },
      child: waits
          ? Semantics(label: said, child: const ProgressMark())
          : Text(said),
    );
  }
}
