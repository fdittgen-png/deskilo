// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the server refuses to match a movement to a supplier's credit, or to take
// the match back, read once from the detail of the refusal. The words are
// chosen from these values (money_refusal_words.dart), never from the server's
// own keys.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../../core/trace/trace_logger.dart';

/// Why a supplier's refund was refused, where the app has words for that reason alone.
enum SupplierRefundRefusal {
  /// Nothing is left of the credit note: a bill or another movement used it.
  nothingLeft,

  /// The match is taken back without saying why.
  reasonMissing,

  /// The movement is dated inside a closed period of the books.
  closedPeriod,
}

/// [details] (the refusal's JSON detail) read as a [SupplierRefundRefusal]; null when it says none of them.
SupplierRefundRefusal? supplierRefundRefusalFromJson(String? details) {
  if (details == null) return null;
  try {
    final r = JsonReader.of(jsonDecode(details), context: 'supplier refund refusal');
    return switch ((r.stringOrNull('field'), r.stringOrNull('reason'), r.stringOrNull('what'))) {
      ('credit', 'nothing_left', _) => SupplierRefundRefusal.nothingLeft,
      ('reason', 'required', _) => SupplierRefundRefusal.reasonMissing,
      (_, _, 'refund') => SupplierRefundRefusal.closedPeriod,
      _ => null,
    };
  } on Object catch (e, st) {
    // a detail that is not our JSON is no hint: the general words stand
    TraceLogger.instance.log(
      TraceLevel.debug,
      'money',
      'the detail of a supplier refund refusal was not read',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}
