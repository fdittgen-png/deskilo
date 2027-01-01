// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A period that is over, until the day that is now: what a period that still
// runs is compared with.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'kpi_contract.dart' show exactMinor;

/// A figure of an earlier period until the day and hour that is now.
@immutable
class BiSameDays {
  const BiSameDays({required this.value, this.onFewDays = false});

  final num value;

  /// More than half of the whole period fell on a few of its days: then these
  /// days only say whether those have been.
  final bool onFewDays;

  @override
  bool operator ==(Object other) => other is BiSameDays && other.value == value && other.onFewDays == onFewDays;

  @override
  int get hashCode => Object.hash(value, onFewDays);
}

/// What was invoiced, credited and collected in months that are over until
/// the day that is now, and how much of the whole months fell on their
/// strongest days (how many days these are is the setting `kpi.few_days`).
typedef FinanceSameDaysKpi = ({
  int invoicedMinor,
  int creditNotesMinor,
  int collectedMinor,
  int fewDaysInvoicedMinor,
  int fewDaysCollectedMinor,
});

/// The same days in the answer [r]; null for months without them, from an
/// older server, and when an amount could not travel exactly.
FinanceSameDaysKpi? financeSameDaysFrom(JsonReader r) {
  if (r.raw('same_days') case final Map<String, Object?> days) {
    final d = JsonReader(days, context: 'same_days');
    return switch ((
      exactMinor(d.raw('invoiced_minor')),
      exactMinor(d.raw('credit_notes_minor')),
      exactMinor(d.raw('collected_minor')),
      exactMinor(d.raw('few_days_invoiced_minor')),
      exactMinor(d.raw('few_days_collected_minor')),
    )) {
      (final invoiced?, final credited?, final collected?, final fewInvoiced?, final fewCollected?) => (
        invoicedMinor: invoiced,
        creditNotesMinor: credited,
        collectedMinor: collected,
        fewDaysInvoicedMinor: fewInvoiced,
        fewDaysCollectedMinor: fewCollected,
      ),
      _ => null,
    };
  }
  return null;
}
