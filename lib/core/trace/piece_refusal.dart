// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4372 -- a counter return refused for a piece it named (DKL08, `"reason": "piece"`, 1067), read from its keys: the tag
// that was not sold on the line or is back already, or none when the pieces named are not as many as come back. Never
// the server's sentence.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../codes/dk_code.dart';
import '../data/server_error.dart';
import 'trace_logger.dart';

/// The refusal [error] carries for a piece of a return, or null when it is not one: [tag] names the piece refused, null
/// when the count of pieces named is what was refused.
({String? tag})? pieceRefusalOf(Object error) {
  if (serverErrorCode(error) != DkCode.dkl08) return null;
  final raw = serverErrorDetails(error);
  if (raw == null) return null;
  try {
    final r = JsonReader.of(jsonDecode(raw), context: DkCode.dkl08);
    return switch (r.stringOrNull('reason')) {
      'piece' => (tag: r.stringOrNull('tag')),
      _ => null,
    };
  } on FormatException catch (e, st) {
    TraceLogger.instance.warn(
      'money',
      'a return refusal carried details that are not its keys',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}
