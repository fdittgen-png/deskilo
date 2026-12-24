// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1449 — answering a recurring expense, where the AMOUNT decides what
// the write means.
//
// At the amount the validators already approved, the occurrence is born
// settled. At any other amount it is a new claim: an explanation is
// mandatory and it goes back through the expense validation. A rejected
// occurrence is always a resend, so it always needs one.
//
// All of that lived in a card widget: `differs` was computed in
// `build`, the refusal was a snackbar inside `_confirm`, and the
// sentence the person reads afterwards was chosen from the same boolean
// re-derived a second time. Which means the rule was stated three times
// and checked nowhere — and the missing-explanation branch never
// reached the repository only because the widget remembered to return.
// Here the COMMAND refuses, so the write cannot happen without the
// reason whatever a future caller forgets.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../domain/business_contract.dart';
import '../domain/expense_repository.dart';
import '../domain/expense_schedule.dart';
import '../domain/schedule_cadence.dart';

/// What answering an occurrence at a given amount means.
enum OccurrenceAnswer {
  /// No amount to answer with: nothing was asked, so nothing is written.
  noAmount,

  /// A different amount, and no explanation. REFUSED — the validators
  /// would receive a changed figure with nothing to judge it by.
  explanationMissing,

  /// A different amount with its explanation: filed, and it counts once
  /// the validators confirm.
  forValidation,

  /// The validated amount: settled on the spot.
  settled,
}

/// Whether answering [occurrence] with [amountCents] needs one.
///
/// The card asks this to decide whether to SHOW the explanation field,
/// the command asks it to decide whether to write — one sentence read
/// twice rather than two conditions that can drift apart.
bool needsExplanation(ExpenseOccurrence occurrence, int? amountCents) {
  if (occurrence.status == OccurrenceStatus.rejected) return true;
  final scheduled = occurrence.scheduledAmountCents;
  return scheduled != null && amountCents != null && amountCents != scheduled;
}

/// What answering [occurrence] with [amountCents] and [reason] means.
OccurrenceAnswer _occurrenceAnswer({
  required ExpenseOccurrence occurrence,
  required int? amountCents,
  required String reason,
}) {
  if (amountCents == null || amountCents <= 0) return OccurrenceAnswer.noAmount;
  if (!needsExplanation(occurrence, amountCents)) {
    return OccurrenceAnswer.settled;
  }
  return reason.trim().isEmpty
      ? OccurrenceAnswer.explanationMissing
      : OccurrenceAnswer.forValidation;
}

/// Whether a schedule may still be ended.
///
/// A rejected or already-ended schedule has nothing left to stop, and
/// the button that offers it and the write that performs it read the
/// same sentence here rather than each their own condition.
bool canEndSchedule(ScheduleStatus status) =>
    status == ScheduleStatus.pending || status == ScheduleStatus.active;

/// A schedule needs a name and an amount above zero.
///
/// Not a formality: a nameless recurring line reappears every month with
/// nothing to recognise it by, and a zero amount schedules nothing.
bool isSchedulable({required String title, required int? amountCents}) =>
    title.trim().isNotEmpty && amountCents != null && amountCents > 0;

/// What a schedule carries beside its amount and its rule: the note, the
/// VAT every occurrence carries, and the supplier it pays.
class ScheduleDetails {
  const ScheduleDetails({this.description = '', this.vat, this.supplierId});

  final String description;

  /// {percent, deductible_pct, asset}; null: no VAT is recorded.
  final Map<String, Object?>? vat;

  /// An active supplier of the workspace; null: it pays no one named.
  final String? supplierId;
}

/// A schedule the command writes: a name, an amount above zero, and (#5217) an interval and a count inside the
/// server's bounds, refused here before anything is written.
bool _writable(String title, int? amountCents, int every, int? repeatCount) =>
    isSchedulable(title: title, amountCents: amountCents) &&
    isScheduleCadence(every: every, repeatCount: repeatCount);

/// Recurring expenses, as the decisions behind them.
class ExpenseSchedules {
  const ExpenseSchedules(this._money);

  final ExpenseRepository _money;

  /// Schedules a recurring expense; false when it was refused and
  /// NOTHING was written.
  Future<bool> schedule({
    required String workspaceId,
    required String title,
    required int? amountCents,
    required DateTime startsOn,
    required ScheduleUnit unit,
    int every = 1,
    int? repeatCount,
    DateTime? endsOn,
    ScheduleDetails details = const ScheduleDetails(),
  }) async {
    if (!_writable(title, amountCents, every, repeatCount)) return false;
    final id = await _money.createExpenseSchedule(
      workspaceId: workspaceId,
      title: title.trim(),
      amountCents: amountCents!,
      startsOn: startsOn,
      unit: unit,
      every: every,
      repeatCount: repeatCount,
      endsOn: endsOn,
      description: details.description,
    );
    // #2357 — the VAT every occurrence carries.
    final vat = details.vat;
    if (vat != null) await _money.setExpenseScheduleVat(id, vat);
    // The supplier is named on the schedule that now exists, so a refused
    // schedule never names one.
    final supplierId = details.supplierId;
    if (supplierId != null) {
      await _money.setExpenseScheduleSupplier(id, supplierId);
    }
    return true;
  }

  /// #5203 -- saves a contract the business pays itself, and says what it came to. Nothing is sent for a draft
  /// without its supplier or with a value the server refuses; a value refused by the server (DKX13) saves nothing,
  /// nor does a second live contract of the same supplier, amount and rhythm (DKX14).
  Future<BusinessContractOutcome> contract({
    required String workspaceId,
    required BusinessContractDraft draft,
    required String requestId,
  }) async {
    final problem = businessContractProblem(draft);
    if (problem != null) return problem;
    try {
      await _money.saveBusinessContract(workspaceId, draft, requestId: requestId);
    } on Object catch (e, st) {
      final code = serverErrorCode(e);
      if (code == DkCode.dkx13) return BusinessContractOutcome.refused;
      if (code == DkCode.dkx14) return BusinessContractOutcome.alreadyLive;
      Error.throwWithStackTrace(e, st); // the guarded caller traces every other failure
    }
    return BusinessContractOutcome.saved;
  }

  /// Gives [schedule], a contract of the business, the price [amountCents] from the first period on or after
  /// [effectiveFrom], and says what it came to. Nothing is sent without an amount above zero.
  Future<BusinessContractChangeOutcome> changeContract({
    required ExpenseSchedule schedule,
    required int? amountCents,
    required DateTime effectiveFrom,
    required String requestId,
  }) async {
    if (amountCents == null || amountCents <= 0) return BusinessContractChangeOutcome.amount;
    try {
      await _money.changeBusinessContract(
        schedule.workspaceId,
        scheduleId: schedule.id,
        amountCents: amountCents,
        effectiveFrom: effectiveFrom,
        requestId: requestId,
      );
    } on Object catch (e, st) {
      final code = serverErrorCode(e);
      if (code == DkCode.dkx14) return BusinessContractChangeOutcome.alreadyLive;
      if (code == DkCode.dkx13) {
        return switch (BusinessContractField.of(serverErrorDetails(e))) {
          BusinessContractField.amount => BusinessContractChangeOutcome.amount,
          BusinessContractField.effectiveFrom => BusinessContractChangeOutcome.effectiveFrom,
          BusinessContractField.unknown => BusinessContractChangeOutcome.refused,
        };
      }
      Error.throwWithStackTrace(e, st); // the guarded caller traces every other failure
    }
    return BusinessContractChangeOutcome.changed;
  }

  /// Ends [schedule], a contract of the business, on [endsOn] with its [reason] (may be empty).
  Future<BusinessContractEndOutcome> endContract({
    required ExpenseSchedule schedule,
    required DateTime endsOn,
    required String requestId,
    String reason = '',
  }) async {
    if (reason.trim().length > contractEndReasonMax) return BusinessContractEndOutcome.reasonTooLong;
    try {
      await _money.endBusinessContract(
        schedule.workspaceId,
        scheduleId: schedule.id,
        endsOn: endsOn,
        reason: reason.trim(),
        requestId: requestId,
      );
    } on Object catch (e, st) {
      if (serverErrorCode(e) == DkCode.dkx13) return BusinessContractEndOutcome.refused;
      Error.throwWithStackTrace(e, st); // the guarded caller traces every other failure
    }
    return BusinessContractEndOutcome.ended;
  }

  /// Ends [schedule], a person's own; false when there was nothing left to end, or when it is a contract, which
  /// ends through [endContract] or with its lease.
  Future<bool> end(ExpenseSchedule schedule) async {
    if (!canEndSchedule(schedule.status) || schedule.contractId != null) return false;
    await _money.cancelExpenseSchedule(schedule.id);
    return true;
  }

  /// Answers [occurrence], and says which answer it was.
  ///
  /// Nothing is written for [OccurrenceAnswer.noAmount] or
  /// [OccurrenceAnswer.explanationMissing]: the refusal is the command's,
  /// not the widget's.
  Future<OccurrenceAnswer> answer({
    required ExpenseOccurrence occurrence,
    required int? amountCents,
    required String reason,
  }) async {
    final answer = _occurrenceAnswer(
      occurrence: occurrence,
      amountCents: amountCents,
      reason: reason,
    );
    if (answer == OccurrenceAnswer.noAmount ||
        answer == OccurrenceAnswer.explanationMissing) {
      return answer;
    }
    await _money.confirmExpenseOccurrence(
      occurrenceId: occurrence.id,
      amountCents: amountCents!,
      reason: reason.trim(),
    );
    return answer;
  }
}
