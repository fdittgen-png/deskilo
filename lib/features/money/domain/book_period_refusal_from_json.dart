// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why a period of the books was not closed, read once from the detail of the refusal. The words are chosen from it
// (money_refusal_words.dart), never from the server's own keys.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/trace/trace_logger.dart';

/// What the refusal [details] (its JSON detail) says: from which day the period can be closed where it is not over, whether
/// a day of it is closed already, and whether filing a VAT return would have closed it. Null when nothing can be read.
({DateTime? from, bool overlap, bool ofReturn})? bookPeriodRefusalFromJson(String? details) {
  if (details == null) return null;
  try {
    final r = JsonReader.of(jsonDecode(details), context: 'book period refusal');
    return (
      from: DateTime.tryParse(r.stringOr('from')),
      overlap: r.stringOrNull('reason') == 'overlap',
      ofReturn: r.stringOrNull('what') == 'return',
    );
  } on Object catch (e, st) {
    // a detail that is not our JSON is no hint: the general words stand
    TraceLogger.instance.log(
      TraceLevel.debug,
      'money',
      'the detail of a refused closing of a period was not read',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}
