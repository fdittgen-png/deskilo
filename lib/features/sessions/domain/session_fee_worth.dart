// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a class was worth, as a fee that is a share of it reads it: what is not in the worth, and the worth of a confirmed
// class that changed since. The server reckons every amount; a refund or an invoice after the confirmation changes the worth.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'session_fee_rules.dart' show feeDayOf;

/// What is not in the worth of a class.
enum FeeWorthGap {
  /// Somebody has still to pay: the worth waits for it.
  toPay('to_pay'),

  /// The rest is on no invoice yet: the worth waits for it.
  notInvoiced('not_invoiced'),

  /// A visit by membership, which has no price of its own.
  membership('membership'),
  otherCurrency('other_currency'),

  /// A sale that cannot be shared out over its classes.
  unreadable('unreadable'),

  /// A gap this app does not know.
  other('');

  const FeeWorthGap(this.wire);

  /// The gap as the server writes it.
  final String wire;

  /// Whether the worth is complete once this is settled, so that the class waits for it.
  bool get waits => this == toPay || this == notInvoiced;

  /// The gaps [r] names under `worth_missing`; none when it names nothing.
  static List<FeeWorthGap> read(JsonReader r) => [
    if (r.raw('worth_missing') != null)
      for (final wire in r.list('worth_missing'))
        values.where((g) => g != other && g.wire == wire).firstOrNull ?? other,
  ];
}

/// What a class was worth in the currency of a statement, VAT included, and what is not in it.
typedef FeeWorth = ({int minor, List<FeeWorthGap> missing});

/// A confirmed class whose worth changed since, named on the open statement that can take the difference over.
@immutable
class FeeWorthChange {
  const FeeWorthChange({
    required this.lineId,
    required this.sharePoints,
    required this.worthThen,
    required this.worthNow,
    required this.feePaid,
    required this.feeNow,
    this.practitionerName,
    this.serviceName,
    this.day,
  });

  /// Reads one entry of a statement's `worth_changed`.
  factory FeeWorthChange.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_fee_statement.worth_changed');
    return FeeWorthChange(
      lineId: r.string('line_id'),
      practitionerName: r.stringOrNull('practitioner_name'),
      serviceName: r.stringOrNull('service_name'),
      day: feeDayOf(r.stringOrNull('day')),
      sharePoints: r.integer('share_points'),
      worthThen: r.integer('worth_then'),
      worthNow: r.integer('worth_now'),
      feePaid: r.integer('fee_paid'),
      feeNow: r.integer('fee_now'),
    );
  }

  /// The confirmed line a correction names.
  final String lineId;
  final String? practitionerName;
  final String? serviceName;
  final DateTime? day;

  /// The share, in hundredths of a percent.
  final int sharePoints;

  /// The worth the class was last paid by.
  final int worthThen;
  final int worthNow;

  /// The fee with every correction so far.
  final int feePaid;

  /// The fee the worth of now earns.
  final int feeNow;
}
