// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4522 (FIN-15) -- the payment terms as the business keeps them: profiles with the days a document is due after its date
// (to the end of that month or not), an early-payment discount, the late penalty and the recovery indemnity. One of them is
// the business's default; a member or a supplier may name its own. The server keeps them (`payment_term_profiles`, 1013) and
// reads a profile through one function (`payment_term_profile`); the day a document falls due follows one rule, the same here
// as `payment_term_due_on` there.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show ClauseTerms;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart' show visibleForTesting;

/// One payment-term profile of a business.
class PaymentTermProfile {
  const PaymentTermProfile({
    required this.id,
    required this.code,
    this.label = '',
    this.sortOrder = 1000,
    this.builtIn = false,
    this.isDefault = false,
    this.retired = false,
    this.dueDays = 30,
    this.endOfMonth = false,
    this.discountPercent,
    this.discountDays,
    this.latePenaltyRate,
    this.recoveryIndemnityMinor,
    this.clauses = const {},
  });

  factory PaymentTermProfile.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'payment_term_profiles');
    return PaymentTermProfile(
      id: r.string('id'),
      code: r.string('code'),
      label: r.stringOr('label'),
      sortOrder: r.intOrNull('sort_order') ?? 1000,
      builtIn: r.isTrue('built_in'),
      isDefault: r.isTrue('is_default'),
      retired: r.isTrue('retired') || r.stringOrNull('retired_at') != null,
      dueDays: r.integer('due_days'),
      endOfMonth: r.isTrue('end_of_month'),
      discountPercent: r.doubleOrNull('discount_percent'),
      discountDays: r.intOrNull('discount_days'),
      latePenaltyRate: r.doubleOrNull('late_penalty_rate'),
      recoveryIndemnityMinor: r.intOrNull('recovery_indemnity_minor'),
      clauses: {
        for (final e in r.objectOrEmpty('clauses').entries)
          if (e.value is String) e.key: e.value! as String,
      },
    );
  }

  final String id;

  /// The stable key: never changes.
  final String code;

  /// The business's own words; empty for a built-in one that keeps the app's.
  final String label;
  final int sortOrder;
  final bool builtIn;

  /// The business's default: what a member or a supplier with no profile of its own is due after.
  final bool isDefault;

  /// Retired: not offered any more; kept by whoever already names it.
  final bool retired;

  /// The days after a document's date it falls due (0..365).
  final int dueDays;

  /// Then to the last day of that month.
  final bool endOfMonth;

  /// The early-payment discount: its percent and the days it holds, both or neither.
  final double? discountPercent;
  final int? discountDays;

  /// The late penalty, as a yearly rate in percent.
  final double? latePenaltyRate;

  /// The recovery indemnity, in minor units of the business's currency.
  final int? recoveryIndemnityMinor;

  /// The clause texts the profile keeps from before (payment_terms, escompte, late_penalty, recovery_indemnity).
  final Map<String, String> clauses;

  /// The day a document dated [day] falls due.
  DateTime dueOn(DateTime day) =>
      paymentTermDueOn(day, dueDays, endOfMonth: endOfMonth);

  /// What a document under this profile prints, its amounts in [currency] (as `invoice_legal_snapshot` freezes it, 1062).
  ClauseTerms clauseTerms(String currency) => ClauseTerms(
        dueDays: dueDays,
        endOfMonth: endOfMonth,
        discountPercent: discountPercent,
        discountDays: discountDays,
        latePenaltyRate: latePenaltyRate,
        recoveryIndemnityMinor: recoveryIndemnityMinor,
        currency: currency,
      );

  /// #4715 -- the profile as an invoice's legal snapshot holds it (`terms`, 1062), its amounts in [currency].
  Map<String, Object?> snapshotTerms(String currency) => {
        'code': code,
        'due_days': dueDays,
        'end_of_month': endOfMonth,
        'discount_percent': discountPercent,
        'discount_days': discountDays,
        'late_penalty_rate': latePenaltyRate,
        'recovery_indemnity_minor': recoveryIndemnityMinor,
        'currency': currency,
      };
}

/// The profile in force for a member who names [ownId] (null: none of their own): that one, else the business's default; null
/// where [profiles] hold neither -- as `invoice_legal_snapshot` and `invoice_maturity_freeze` read it.
PaymentTermProfile? profileInForce(List<PaymentTermProfile> profiles, String? ownId) => ownId == null
    ? profiles.where((p) => p.isDefault).firstOrNull
    : profiles.where((p) => p.id == ownId).firstOrNull;

/// #4862 -- the day a new invoice of service [day] is offered to fall due: after the [terms] in force where the business keeps
/// profiles, else after the registered term of [days].
DateTime offeredDueOn(DateTime day, PaymentTermProfile? terms, {required int days}) =>
    terms?.dueOn(day) ?? paymentTermDueOn(day, days);

/// The day a document dated [day] falls due after [days], to the end of that month when [endOfMonth] (`payment_term_due_on`).
@visibleForTesting
DateTime paymentTermDueOn(DateTime day, int days, {bool endOfMonth = false}) {
  final due = DateTime(day.year, day.month, day.day + days);
  return endOfMonth ? DateTime(due.year, due.month + 1, 0) : due;
}

/// The day a bill dated [day] falls due: after the supplier's profile [profileId] where [profiles] holds it, else its [days];
/// null where the supplier agreed neither.
DateTime? billDueOn(
  DateTime day, {
  String? profileId,
  int? days,
  List<PaymentTermProfile> profiles = const [],
}) {
  final profile = profileId == null
      ? null
      : profiles.where((p) => p.id == profileId).firstOrNull;
  if (profile != null) return profile.dueOn(day);
  return days == null ? null : paymentTermDueOn(day, days);
}

/// What a profile is saved with: everything a person sets on it.
class PaymentTermProfileDraft {
  const PaymentTermProfileDraft({
    this.label = '',
    this.dueDays = 30,
    this.endOfMonth = false,
    this.discountPercent,
    this.discountDays,
    this.latePenaltyRate,
    this.recoveryIndemnityMinor,
    this.isDefault = false,
  });

  factory PaymentTermProfileDraft.of(PaymentTermProfile p) =>
      PaymentTermProfileDraft(
        label: p.label,
        dueDays: p.dueDays,
        endOfMonth: p.endOfMonth,
        discountPercent: p.discountPercent,
        discountDays: p.discountDays,
        latePenaltyRate: p.latePenaltyRate,
        recoveryIndemnityMinor: p.recoveryIndemnityMinor,
        isDefault: p.isDefault,
      );

  final String label;
  final int dueDays;
  final bool endOfMonth;
  final double? discountPercent;
  final int? discountDays;
  final double? latePenaltyRate;
  final int? recoveryIndemnityMinor;
  final bool isDefault;

  /// The same values, made the business's default.
  PaymentTermProfileDraft asDefault() => PaymentTermProfileDraft(
    label: label,
    dueDays: dueDays,
    endOfMonth: endOfMonth,
    discountPercent: discountPercent,
    discountDays: discountDays,
    latePenaltyRate: latePenaltyRate,
    recoveryIndemnityMinor: recoveryIndemnityMinor,
    isDefault: true,
  );

  Map<String, Object?> toJson() => {
    'label': label,
    'due_days': dueDays,
    'end_of_month': endOfMonth,
    'discount_percent': discountPercent,
    'discount_days': discountDays,
    'late_penalty_rate': latePenaltyRate,
    'recovery_indemnity_minor': recoveryIndemnityMinor,
    'is_default': isDefault,
  };
}

/// A part of a draft a person sets, and that [paymentTermDraftCheck] can refuse.
enum PaymentTermField { name, dueDays, discount, penalty }

/// The parts of [draft] the server would refuse (1013): a name for one that is not [builtIn], a term of 0..365 days, a
/// discount with a percent below 100 and its days or neither, a penalty and an indemnity that are not negative.
Set<PaymentTermField> paymentTermDraftCheck(
  PaymentTermProfileDraft draft, {
  bool builtIn = false,
}) {
  final pct = draft.discountPercent;
  final days = draft.discountDays;
  return {
    if (draft.label.trim().isEmpty && !builtIn ||
        draft.label.trim().length > 80)
      PaymentTermField.name,
    if (draft.dueDays < 0 || draft.dueDays > 365) PaymentTermField.dueDays,
    if ((pct == null) != (days == null) ||
        pct != null && (pct <= 0 || pct >= 100) ||
        days != null && (days < 0 || days > 365))
      PaymentTermField.discount,
    if ((draft.latePenaltyRate ?? 0) < 0 ||
        (draft.latePenaltyRate ?? 0) > 100 ||
        (draft.recoveryIndemnityMinor ?? 0) < 0)
      PaymentTermField.penalty,
  };
}

/// Reads and keeps the payment-term profiles of a business.
abstract interface class PaymentTermProfileRepository {
  /// Every profile, active and retired, in the business's order.
  Future<List<PaymentTermProfile>> profiles(String workspaceId);

  /// A new profile (no [id]) or the new values of [id].
  Future<PaymentTermProfile> save(
    String workspaceId, {
    String? id,
    required PaymentTermProfileDraft draft,
    required String requestId,
  });

  /// Retires [id], or brings it back.
  Future<void> setRetired(
    String workspaceId,
    String id, {
    required bool retired,
    required String requestId,
  });

  /// The profile [memberId] names of its own; null when it follows the business's default.
  Future<String?> memberProfileId(String workspaceId, String memberId);

  /// Every member of [workspaceId] that names a profile of its own: member id -> profile id.
  Future<Map<String, String>> memberProfiles(String workspaceId);

  /// Asks that [memberId] be due after [profileId] (null: the business's default again): a payment_terms_change request that
  /// validators decide, as the clause texts are.
  Future<String> requestMemberProfile(
    String memberId, {
    required String? profileId,
    String reason = '',
  });
}
