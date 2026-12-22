// SPDX-License-Identifier: AGPL-3.0-or-later
part of 'tax_value.dart';

/// `withdrawal_period` (key `online_pass`): for how many [days] after an online purchase a withdrawal notice can be sent,
/// whether a class of a fixed date bought singly is left out, and who confirmed both and when (`YYYY-MM-DD`).
class WithdrawalPeriodValue extends TaxValue {
  const WithdrawalPeriodValue({
    required this.days,
    required this.datedClassExcepted,
    required this.confirmedBy,
    required this.confirmedOn,
  });

  /// The value a row holds.
  WithdrawalPeriodValue.read(JsonReader r)
    : this(
        days: r.integer('days'),
        datedClassExcepted: r.boolOr('dated_class_excepted', fallback: true),
        confirmedBy: r.string('confirmed_by'),
        confirmedOn: r.string('confirmed_on'),
      );

  final int days;
  final bool datedClassExcepted;
  final String confirmedBy;
  final String confirmedOn;

  @override
  TaxDomain get domain => TaxDomain.withdrawalPeriod;

  @override
  Map<String, Object?> toJson() => {
    'days': days,
    'dated_class_excepted': datedClassExcepted,
    'confirmed_by': confirmedBy,
    'confirmed_on': confirmedOn,
  };
}
