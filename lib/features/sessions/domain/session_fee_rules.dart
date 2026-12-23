// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a freelance teacher earns under an engagement: an amount per session or per hour, for every service or for one, from a
// day until a day. The server keeps the rules and decides every one; [feeRuleProblem] is what a sheet checks before it asks.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, isoDay;
import 'package:meta/meta.dart';

/// What a fee is counted by.
enum FeeBasis {
  session('session'),
  hour('hour');

  const FeeBasis(this.wire);

  /// The basis as the server writes it.
  final String wire;

  /// The basis [wire] names; null for none, or for one this app does not know.
  static FeeBasis? of(String? wire) => values.where((b) => b.wire == wire).firstOrNull;
}

/// The calendar day an ISO text names, at midnight; null for none.
DateTime? feeDayOf(String? iso) {
  if (iso == null) return null;
  final d = DateTime.parse(iso);
  return DateTime(d.year, d.month, d.day);
}

/// One rule: what a teacher earns under an engagement from a day on.
@immutable
class SessionFeeRule {
  const SessionFeeRule({
    required this.id,
    required this.engagementId,
    required this.practitionerId,
    required this.basis,
    required this.amountMinor,
    required this.currency,
    required this.validFrom,
    this.serviceId,
    this.serviceName,
    this.validUntil,
    this.usedUntil,
  });

  /// Reads one entry of `session_fee_rules_v1`.
  factory SessionFeeRule.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_fee_rules_v1');
    return SessionFeeRule(
      id: r.string('id'),
      engagementId: r.string('engagement_id'),
      practitionerId: r.string('practitioner_id'),
      serviceId: r.stringOrNull('service_id'),
      serviceName: r.stringOrNull('service_name'),
      basis: FeeBasis.of(r.string('basis')),
      amountMinor: r.integer('amount_minor'),
      currency: r.string('currency'),
      validFrom: feeDayOf(r.string('valid_from'))!,
      validUntil: feeDayOf(r.stringOrNull('valid_until')),
      usedUntil: feeDayOf(r.stringOrNull('used_until')),
    );
  }

  final String id;
  final String engagementId;
  final String practitionerId;

  /// The one service the rule is for; null for every service of the engagement.
  final String? serviceId;
  final String? serviceName;

  /// Null for a basis this app does not know: the rule is then shown and never changed here.
  final FeeBasis? basis;
  final int amountMinor;
  final String currency;
  final DateTime validFrom;

  /// The first day the rule no longer runs; null while it goes on.
  final DateTime? validUntil;

  /// The last day a confirmed statement paid with this rule; null while none did. From then on it is ended, never changed.
  final DateTime? usedUntil;

  /// Whether the rule ended by [day].
  bool endedBy(DateTime day) => validUntil != null && !DateTime(day.year, day.month, day.day).isBefore(validUntil!);

  /// The first day this rule may end on: after its start, and after the last day it paid.
  DateTime get earliestEnd {
    final last = usedUntil != null && usedUntil!.isAfter(validFrom) ? usedUntil! : validFrom;
    return DateTime(last.year, last.month, last.day + 1);
  }

  /// The draft that keeps everything of this rule but its end.
  SessionFeeRuleDraft endingOn(DateTime? until) => SessionFeeRuleDraft(
    id: id,
    engagementId: engagementId,
    serviceId: serviceId,
    basis: basis,
    amountMinor: amountMinor,
    validFrom: validFrom,
    validUntil: until,
  );
}

/// A rule as a person enters it: new without an [id], else a change of that rule.
@immutable
class SessionFeeRuleDraft {
  const SessionFeeRuleDraft({
    required this.engagementId,
    required this.basis,
    required this.amountMinor,
    required this.validFrom,
    this.id,
    this.serviceId,
    this.validUntil,
  });

  final String? id;
  final String engagementId;
  final String? serviceId;
  final FeeBasis? basis;

  /// Null while the amount typed is not one.
  final int? amountMinor;
  final DateTime? validFrom;
  final DateTime? validUntil;

  /// As `session_fee_rule_save_v1` takes it.
  Map<String, Object?> toJson() => {
    if (id != null) 'id': id,
    'engagement_id': engagementId,
    if (serviceId != null) 'service_id': serviceId,
    'basis': basis?.wire,
    'amount_minor': amountMinor,
    if (validFrom != null) 'valid_from': isoDay(validFrom!),
    if (validUntil != null) 'valid_until': isoDay(validUntil!),
  };
}

/// What can be wrong with a rule a person enters, before it is sent.
enum FeeRuleProblem {
  /// No amount, or one below zero.
  amount,

  /// No first day.
  start,

  /// It ends on or before the day it starts, or before a day it already paid.
  end,

  /// Another rule for the same service of the engagement runs on one of its days.
  overlap,
}

/// The first problem of [draft] beside the rules already there ([held]); null when it may be sent. Two rules, one ending on
/// the day the other starts, do not meet.
FeeRuleProblem? feeRuleProblem(SessionFeeRuleDraft draft, List<SessionFeeRule> held) {
  if ((draft.amountMinor ?? -1) < 0) return FeeRuleProblem.amount;
  final from = draft.validFrom;
  if (from == null) return FeeRuleProblem.start;
  final until = draft.validUntil;
  final changed = held.where((r) => r.id == draft.id).firstOrNull;
  if (until != null && !until.isAfter(from)) return FeeRuleProblem.end;
  if (until != null && changed?.usedUntil != null && until.isBefore(changed!.earliestEnd)) return FeeRuleProblem.end;
  final meets = held.any(
    (r) =>
        r.id != draft.id &&
        r.engagementId == draft.engagementId &&
        r.serviceId == draft.serviceId &&
        (r.validUntil == null || from.isBefore(r.validUntil!)) &&
        (until == null || r.validFrom.isBefore(until)),
  );
  return meets ? FeeRuleProblem.overlap : null;
}
