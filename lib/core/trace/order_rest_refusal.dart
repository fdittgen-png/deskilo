// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the rest of a purchase order was not closed, read from the keys of the refusal, never from its sentence.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../codes/dk_code.dart';
import '../codes/pg_code.dart';
import '../data/server_error.dart';

/// The word the server gave for its refusal in [error], "stale" when the order changed meanwhile; null when [error] is
/// no refusal of a closing.
String? orderRestRefusalWord(Object error) {
  final code = serverErrorCode(error);
  if (code == PgCode.serializationFailure) return 'stale';
  final details = serverErrorDetails(error);
  if (code != DkCode.dkg32 || details == null) return null;
  try {
    return JsonReader.of(jsonDecode(details), context: DkCode.dkg32).stringOrNull('reason');
  } on FormatException {
    // a detail that is not our JSON is no hint: the generic words stand
    return null;
  }
}
