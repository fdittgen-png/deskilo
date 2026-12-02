// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1922 (0334) — what happened to a payment reminder, as the server
// recorded it: the intent (which level, prepared by hand or by the daily
// sweep, for what amount) and its append-only attempts. A status is a
// statement about delivery, never about payment.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// #4418 -- what is known about a reminder's delivery, decoded once.
enum ReminderDelivery {
  prepared('prepared'),
  queued('queued'),
  providerAccepted('provider_accepted'),
  declaredDelivered('declared_delivered'),
  failed('failed'),

  /// The push service never answered: said as such, not as a delivery.
  unanswered('unknown'),

  /// `legacy_unknown`, or a status a newer server sent (#3730): a reminder
  /// from before the evidence was kept.
  legacy('');

  const ReminderDelivery(this.wire);

  /// The status the server stores.
  final String wire;

  /// [raw] as this app reads it; a status it does not know is [legacy].
  static ReminderDelivery fromWire(String? raw) {
    for (final d in values) {
      if (d != legacy && d.wire == raw) return d;
    }
    return legacy;
  }
}

/// #4418 -- who prepared a reminder: by hand, by the daily sweep, or not recorded.
enum ReminderOrigin {
  manual('manual'),
  automatic('automatic'),

  /// `legacy`, or an origin a newer server sent.
  legacy('');

  const ReminderOrigin(this.wire);

  /// The origin the server stores.
  final String wire;

  /// [raw] as this app reads it; an origin it does not know is [legacy].
  static ReminderOrigin fromWire(String? raw) {
    for (final o in values) {
      if (o != legacy && o.wire == raw) return o;
    }
    return legacy;
  }
}

/// The channel of an attempt made by e-mail (#3673).
const _emailChannel = 'email';

/// One delivery attempt of a reminder, as appended on the server.
class ReminderAttempt {
  const ReminderAttempt({
    required this.channel,
    required this.outcome,
    required this.detail,
    required this.at,
  });

  factory ReminderAttempt.fromJson(Map<String, dynamic> json) {
    final r = JsonReader(json, context: 'reminder_attempt');
    return ReminderAttempt(
      channel: r.stringOr('channel'),
      outcome: r.stringOr('outcome'),
      detail: r.stringOr('detail'),
      at: r.dateTime('at'),
    );
  }

  final String channel;
  final String outcome;
  final String detail;
  final DateTime at;
}

/// One reminder and what is known about its delivery.
class ReminderEvidence {
  const ReminderEvidence({
    required this.intentId,
    required this.level,
    required this.origin,
    required this.status,
    required this.preparedAt,
    this.collectibleCents,
    this.currency,
    this.attempts = const [],
  });

  factory ReminderEvidence.fromJson(Map<String, dynamic> json) {
    final r = JsonReader(json, context: 'invoice_reminder_evidence');
    return ReminderEvidence(
      intentId: r.string('intent_id'),
      level: r.integer('level'),
      origin: r.stringOr('origin', 'legacy'),
      status: r.stringOr('status', 'legacy_unknown'),
      preparedAt: r.dateTime('prepared_at'),
      collectibleCents: r.intOrNull('collectible_cents'),
      currency: r.stringOrNull('currency'),
      attempts:
          r.objects('attempts', (row) => ReminderAttempt.fromJson(row.json)),
    );
  }

  final String intentId;
  final int level;

  /// `manual`, `automatic` or `legacy`.
  final String origin;

  /// `prepared`, `queued`, `provider_accepted`, `declared_delivered`,
  /// `failed`, `unknown` or `legacy_unknown`.
  final String status;
  final DateTime preparedAt;
  final int? collectibleCents;
  final String? currency;
  final List<ReminderAttempt> attempts;

  /// [status] as this app reads it.
  ReminderDelivery get delivery => ReminderDelivery.fromWire(status);

  /// [origin] as this app reads it.
  ReminderOrigin get preparedBy => ReminderOrigin.fromWire(origin);

  /// The reminder left by e-mail (#3673): its provider is the e-mail
  /// provider and a confirmation is a person's.
  bool get sentByEmail => attempts.any((a) => a.channel == _emailChannel);
}
