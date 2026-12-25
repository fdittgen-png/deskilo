// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whose payment a movement of the bank already is, read once from the detail of
// the refusal to give it to another customer. The words are chosen from it
// (money_refusal_words.dart), never from the server's own keys.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../../core/trace/trace_logger.dart';

/// The customer the refusal [details] (its JSON detail) says the movement is recorded for: their name, empty when the
/// server knows none; null when the refusal is about something else.
String? bankRecordedForFromJson(String? details) {
  if (details == null) return null;
  try {
    final r = JsonReader.of(jsonDecode(details), context: 'bank recorded for refusal');
    return r.stringOrNull('reason') == 'recorded_for' ? r.stringOr('customer').trim() : null;
  } on Object catch (e, st) {
    // a detail that is not our JSON is no hint: the general words stand
    TraceLogger.instance.log(
      TraceLevel.debug,
      'money',
      'the detail of a refused bank match was not read',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}
