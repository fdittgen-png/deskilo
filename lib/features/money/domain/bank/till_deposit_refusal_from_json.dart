// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the server refuses to match a movement to the cash of a till, or to take
// the match back, read once from the detail of the refusal. The words are
// chosen from these values (money_refusal_words.dart), never from the server's
// own keys.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../../core/trace/trace_logger.dart';

/// Why the match with the cash of a till was refused, where the app has words for that reason alone.
enum TillDepositRefusal {
  /// Another movement brought this cash meanwhile.
  nothingLeft,

  /// The day of the till is not closed: what it sent to the bank may still change.
  dayNotClosed,

  /// The day lies in a closed period whose books hold no entries of the till.
  dayNotInBooks,

  /// The movement is dated inside a closed period of the books.
  closedPeriod,
}

/// [details] (the refusal's JSON detail) read as a [TillDepositRefusal]; null when it says none of them.
TillDepositRefusal? tillDepositRefusalFromJson(String? details) {
  if (details == null) return null;
  try {
    final r = JsonReader.of(jsonDecode(details), context: 'till deposit refusal');
    return switch ((r.stringOrNull('field'), r.stringOrNull('reason'), r.stringOrNull('what'))) {
      ('session', 'nothing_left', _) => TillDepositRefusal.nothingLeft,
      ('session', 'day_not_closed', _) => TillDepositRefusal.dayNotClosed,
      ('session', 'day_not_in_books', _) => TillDepositRefusal.dayNotInBooks,
      (_, _, 'deposit') => TillDepositRefusal.closedPeriod,
      _ => null,
    };
  } on Object catch (e, st) {
    // a detail that is not our JSON is no hint: the general words stand
    TraceLogger.instance.log(
      TraceLevel.debug,
      'money',
      'the detail of a till deposit refusal was not read',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}
