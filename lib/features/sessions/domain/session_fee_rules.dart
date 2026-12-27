// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a freelance teacher earns under an engagement: an amount per session or per hour, or a share of what the class was
// worth, for every service or for one, from a day until a day. The server keeps the rules and decides every one;
// [feeRuleProblem] is what a sheet checks before it asks.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, isoDay;
import 'package:meta/meta.dart';

import 'session_fee_on_confirm.dart';

/// What a fee is counted by.
enum FeeBasis {
  session('session'),
  hour('hour'),

  /// A share of what the class was worth.
  share('share');

  const FeeBasis(this.wire);

  /// The basis as the server writes it.
  final String wire;

  /// The basis [wire] names; null for none, or for one this app does not know.
  static FeeBasis? of(String? wire) => values.where((b) => b.wire == wire).firstOrNull;
}

/// The whole of a worth, in hundredths of a percent.
const int _shareWhole = 10000;

/// The fee for [sharePoints] hundredths of a percent of a class worth [worthMinor]: rounded once, half a unit up, never below
/// zero, as the server reckons it.
int feeShareOf(int worthMinor, int sharePoints) =>
    worthMinor <= 0 ? 0 : (worthMinor * sharePoints + _shareWhole ~/ 2) ~/ _shareWhole;

/// The percentage [typed] in hundredths of a percent; null when it is none, has more than two decimals or is more than the
/// whole. A percentage is never grouped, so a point and a comma both part the decimals.
int? feeSharePointsOf(String typed) {
  final read = RegExp(r'^(\d{1,3})(?:[.,](\d{1,2}))?$').firstMatch(typed.trim());
  if (read == null) return null;
  final points = int.parse(read.group(1)!) * 100 + int.parse((read.group(2) ?? '').padRight(2, '0'));
  return points > _shareWhole ? null : points;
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
    this.sharePoints,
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
      sharePoints: r.intOrNull('share_points'),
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

  /// The amount per session or hour; 0 and never shown for a share.
  final int amountMinor;

  /// The share in hundredths of a percent; there exactly when the basis is a share.
  final int? sharePoints;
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
    sharePoints: sharePoints,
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
    this.sharePoints,
    this.id,
    this.serviceId,
    this.validUntil,
    this.onConfirm,
  });

  final String? id;
  final String engagementId;
  final String? serviceId;
  final FeeBasis? basis;

  /// Null while the amount typed is not one.
  final int? amountMinor;

  /// The share in hundredths of a percent; null while what is typed is none. Read for a share alone.
  final int? sharePoints;
  final DateTime? validFrom;
  final DateTime? validUntil;

  /// The choice for the supplier of the engagement, saved with the rule; null leaves it as it is.
  final FeeOnConfirm? onConfirm;

  /// As `session_fee_rule_save_v1` takes it.
  Map<String, Object?> toJson() => {
    if (id != null) 'id': id,
    'engagement_id': engagementId,
    if (serviceId != null) 'service_id': serviceId,
    'basis': basis?.wire,
    'amount_minor': basis == FeeBasis.share ? 0 : amountMinor,
    if (basis == FeeBasis.share) 'share_points': sharePoints,
    if (validFrom != null) 'valid_from': isoDay(validFrom!),
    if (validUntil != null) 'valid_until': isoDay(validUntil!),
    if (onConfirm != null) 'fee_on_confirm': onConfirm!.wire,
  };
}

/// What can be wrong with a rule a person enters, before it is sent.
enum FeeRuleProblem {
  /// No amount, or one below zero.
  amount,

  /// No share, or one that is not between nothing and the whole.
  share,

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
  if (draft.basis == FeeBasis.share) {
    final share = draft.sharePoints ?? -1;
    if (share < 0 || share > _shareWhole) return FeeRuleProblem.share;
  } else if ((draft.amountMinor ?? -1) < 0) {
    return FeeRuleProblem.amount;
  }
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
