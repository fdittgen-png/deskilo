// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the server refuses to explain a payout with payments recorded by hand, or
// to take that back, read once from the detail of the refusal. The words are
// chosen from these values (money_refusal_words.dart), never from the server's
// own keys.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../../core/trace/trace_logger.dart';

/// Why explaining a payout, or taking it back, was refused.
enum RecordedPaymentsRefusal {
  /// A chosen payment changed, or another movement holds it.
  changed,

  /// The movement brought more than the chosen payments.
  tooMuch,

  /// It brought less, and the fee does not explain it.
  difference,

  /// No payment was chosen.
  noPayments,

  /// The bill no longer holds the fee.
  billChanged,

  /// The movement holds no payment recorded by hand any more.
  nothingToTakeBack,

  /// The movement is dated inside a closed period of the books.
  closedPeriod,
}

/// [details] (the refusal's JSON detail) read as a [RecordedPaymentsRefusal]; null when it says none of them.
RecordedPaymentsRefusal? recordedPaymentsRefusalFromJson(String? details) {
  if (details == null) return null;
  try {
    final r = JsonReader.of(jsonDecode(details), context: 'recorded payments refusal');
    if (r.stringOrNull('what') == 'recorded_payments') return RecordedPaymentsRefusal.closedPeriod;
    return switch ((r.stringOrNull('field'), r.stringOrNull('reason'))) {
      ('payments', 'changed') => RecordedPaymentsRefusal.changed,
      ('payments', 'too_much') => RecordedPaymentsRefusal.tooMuch,
      ('payments', 'difference') => RecordedPaymentsRefusal.difference,
      ('payments', 'required') => RecordedPaymentsRefusal.noPayments,
      ('fee', 'bill_changed') => RecordedPaymentsRefusal.billChanged,
      ('line', 'no_recorded_payments') => RecordedPaymentsRefusal.nothingToTakeBack,
      _ => null,
    };
  } on Object catch (e, st) {
    // a detail that is not our JSON is no hint: the general words stand
    TraceLogger.instance.log(TraceLevel.debug, 'money', 'the detail of a payout refusal was not read', error: e, stackTrace: st);
    return null;
  }
}
