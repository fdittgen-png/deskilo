// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5203 -- a recurring cost is paid either by the person who advances it (a member's outlay: they confirm each
// occurrence and are paid back) or by the business itself (a contract: the telephone, the internet, an insurance).
// A contract of the business is the space's schedule, its occurrences are expected obligations the supplier's bill
// is matched to, and nobody is credited (`save_business_contract_v1`, 1216).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'expense_schedule.dart';
import 'purchase.dart';
import 'schedule_cadence.dart';

/// Who pays a recurring cost.
enum SchedulePayer {
  /// The person advances it and is paid back once each occurrence is confirmed.
  person,

  /// The business pays the supplier itself: its bills are matched to the occurrences.
  business,
}

/// What a contract of the business carries.
class BusinessContractDraft {
  const BusinessContractDraft({
    required this.supplierId,
    required this.title,
    required this.amountCents,
    required this.startsOn,
    required this.unit,
    this.every = 1,
    this.repeatCount,
    this.endsOn,
    this.description = '',
  });

  /// The supplier the business pays; null: not chosen yet.
  final String? supplierId;
  final String title;
  final int? amountCents;
  final DateTime startsOn;
  final ScheduleUnit unit;
  final int every;
  final int? repeatCount;
  final DateTime? endsOn;
  final String description;

  /// The command's payload, as `save_business_contract_v1` reads it.
  Map<String, Object?> toJson() => {
    'supplier_id': supplierId,
    'title': title.trim(),
    'amount_cents': amountCents,
    'unit': unit.name,
    'every': every,
    'repeat_count': repeatCount,
    'starts_on': isoDay(startsOn),
    'ends_on': endsOn == null ? null : isoDay(endsOn!),
    'description': description.trim(),
  };
}

/// What saving a contract of the business came to.
enum BusinessContractOutcome {
  /// Saved: its occurrences come from the sweep, its bills are matched to them.
  saved,

  /// No supplier chosen: nothing was sent.
  supplierMissing,

  /// No title, no amount, or a rhythm or an end the server refuses: nothing was sent.
  incomplete,

  /// The server refused a value of it (DKX13): nothing was saved.
  refused,

  /// The supplier already has a live contract of this amount and rhythm (DKX14), perhaps one this person cannot
  /// read: nothing was saved.
  alreadyLive,
}

/// The field a refused change of a contract names (the detail of DKX13).
enum BusinessContractField {
  /// The new price.
  amount('amount'),

  /// The day it counts from.
  effectiveFrom('effective_from'),

  /// Another one, or one this app does not know.
  unknown('');

  const BusinessContractField(this.wireName);

  /// The name the server gives it.
  final String wireName;

  /// The field of a refusal's [detail].
  static BusinessContractField of(String? detail) =>
      values.firstWhere((f) => f.wireName == detail, orElse: () => unknown);
}

/// What changing the price of a contract of the business came to.
enum BusinessContractChangeOutcome {
  /// The new price counts from the first period on or after the day; the periods before it keep theirs.
  changed,

  /// No amount above zero, or the amount the contract has: nothing was sent or changed.
  amount,

  /// A period on or after the day is matched to a bill, or none is left: nothing was changed.
  effectiveFrom,

  /// Another live contract of the supplier has this amount and rhythm: nothing was changed.
  alreadyLive,

  /// The server refused it for another reason it names (not a contract of the business, a lease's): nothing changed.
  refused,
}

/// What ending a contract of the business came to.
enum BusinessContractEndOutcome {
  /// Ended on the day: the open periods after it are gone, the matched ones stay.
  ended,

  /// The reason is longer than [contractEndReasonMax]: nothing was sent.
  reasonTooLong,

  /// The server refused it (not a contract of the business, a lease's): nothing was ended.
  refused,
}

/// The longest reason an end keeps.
const contractEndReasonMax = 300;

/// A changed price as `change_business_contract_v1` answers it. An answer without its facts is a failed read.
class BusinessContractChanged {
  const BusinessContractChanged({
    required this.id,
    required this.contractId,
    required this.previousId,
    required this.effectiveFrom,
  });

  /// Reads the server's answer; throws when a fact is missing or malformed.
  factory BusinessContractChanged.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'business contract change');
    return BusinessContractChanged(
      id: r.string('id'),
      contractId: r.string('contract_id'),
      previousId: r.string('previous_id'),
      effectiveFrom: DateTime.parse(r.string('effective_from')),
    );
  }

  /// The schedule at the new price.
  final String id;

  /// The contract both prices belong to.
  final String contractId;

  /// The schedule at the price before.
  final String previousId;

  /// The first period's day at the new price.
  final DateTime effectiveFrom;
}

/// An ended contract as `end_business_contract_v1` answers it. An answer without its facts is a failed read.
class BusinessContractEnded {
  const BusinessContractEnded({
    required this.id,
    required this.contractId,
    required this.endsOn,
    required this.removed,
  });

  /// Reads the server's answer; throws when a fact is missing or malformed.
  factory BusinessContractEnded.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'business contract end');
    return BusinessContractEnded(
      id: r.string('id'),
      contractId: r.string('contract_id'),
      endsOn: DateTime.parse(r.string('ends_on')),
      removed: r.integer('removed'),
    );
  }

  /// The schedule the end was asked on.
  final String id;
  final String contractId;

  /// The day it ends: the day asked, or an earlier end it already had.
  final DateTime endsOn;

  /// How many expected periods after that day went.
  final int removed;
}

/// Whether [schedule] is a live (pending or active) contract that [draft] would repeat: the same supplier, amount
/// and rhythm, whatever its title and dates. A supplier has one such contract; `save_business_contract_v1` refuses
/// the second.
bool repeatsLiveContract(ExpenseSchedule schedule, BusinessContractDraft draft) =>
    schedule.contractId != null &&
    schedule.supplierId == draft.supplierId &&
    schedule.amountCents == draft.amountCents &&
    schedule.unit == draft.unit &&
    schedule.every == draft.every &&
    (schedule.status == ScheduleStatus.pending || schedule.status == ScheduleStatus.active);

/// Why [draft] cannot be sent, or null when it can.
BusinessContractOutcome? businessContractProblem(BusinessContractDraft draft) {
  if (draft.supplierId == null || draft.supplierId!.isEmpty) {
    return BusinessContractOutcome.supplierMissing;
  }
  final cents = draft.amountCents;
  final end = draft.endsOn;
  if (draft.title.trim().isEmpty ||
      draft.title.trim().length > 80 ||
      cents == null ||
      cents <= 0 ||
      !isScheduleCadence(every: draft.every, repeatCount: draft.repeatCount) ||
      (end != null && end.isBefore(draft.startsOn))) {
    return BusinessContractOutcome.incomplete;
  }
  return null;
}

/// #5203 PR 3 -- "this comes back every month": the contract an approved bill recorded from a bank debit proposes,
/// or null when it proposes none. Proposed: the bill's supplier and amount, monthly from the debit's day one month
/// later (this month's bill is already recorded, so its month needs no expectation), titled by the supplier. None
/// for a document that is not an approved bill, for a bill not recorded from a debit ([debitDay] null), for a bill
/// without its supplier, for a bill in another currency than the space's [currency] (a contract is in the space's),
/// or when [schedules] hold a live contract the proposal would repeat (same supplier, amount and rhythm).
BusinessContractDraft? recurringContractOffer({
  required PurchaseDetail bill,
  required DateTime? debitDay,
  required Iterable<ExpenseSchedule> schedules,
  required String currency,
}) {
  final s = bill.summary;
  final supplierId = s.supplierId;
  final cents = bill.grossCents;
  if (s.kind != PurchaseKind.bill || s.state != PurchaseState.approved) return null;
  if (debitDay == null || supplierId == null || supplierId.isEmpty || cents <= 0) return null;
  if (s.currency.isNotEmpty && s.currency != currency) return null;
  final next = scheduleFirstDates(startsOn: debitDay, unit: ScheduleUnit.month, every: 1, count: 2).last;
  final proposal = BusinessContractDraft(
    supplierId: supplierId,
    title: bill.supplierName ?? '',
    amountCents: cents,
    startsOn: next,
    unit: ScheduleUnit.month,
  );
  // The server's own refusal rule (DKX14), read on the proposal itself: a contract of the supplier and amount in
  // another rhythm (a quarterly one) does not cover a monthly bill, and the server would save the monthly one. A
  // looser check here would hide an offer the server accepts.
  if (schedules.any((c) => repeatsLiveContract(c, proposal))) return null;
  return proposal;
}
