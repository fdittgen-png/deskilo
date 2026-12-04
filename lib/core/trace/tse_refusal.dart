// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- a German sale refused at the finalize because no TSE signed it yet (DKL01, `"reason": "tse_unsigned"`,
// migration 1067), read from its keys. Never the server's sentence.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../codes/dk_code.dart';
import '../data/server_error.dart';
import 'trace_logger.dart';

/// Whether [error] is the finalize's refusal of a sale the TSE has not signed.
bool isTseUnsigned(Object error) {
  if (serverErrorCode(error) != DkCode.dkl01) return false;
  final raw = serverErrorDetails(error);
  if (raw == null) return false;
  try {
    return switch (JsonReader.of(
      jsonDecode(raw),
      context: DkCode.dkl01,
    ).stringOrNull('reason')) {
      'tse_unsigned' => true,
      _ => false,
    };
  } on FormatException catch (e, st) {
    TraceLogger.instance.warn(
      'money',
      'a finalize refusal carried details that are not its keys',
      error: e,
      stackTrace: st,
    );
    return false;
  }
}
