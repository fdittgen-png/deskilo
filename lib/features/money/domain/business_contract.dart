// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5203 -- a recurring cost is paid either by the person who advances it (a member's outlay: they confirm each
// occurrence and are paid back) or by the business itself (a contract: the telephone, the internet, an insurance).
// A contract of the business is the space's schedule, its occurrences are expected obligations the supplier's bill
// is matched to, and nobody is credited (`save_business_contract_v1`, 1216).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'expense_schedule.dart';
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
}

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
