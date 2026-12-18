// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- a German sale refused at the finalize because no TSE signed it yet (DKL01, `"reason": "tse_unsigned"`,
// migration 1067), and #4931 a draft refused while the TSE finishes its sale (DKL03, `"reason": "tse_paying"`), read
// from their keys. Never the server's sentence.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../codes/dk_code.dart';
import '../data/server_error.dart';
import 'trace_logger.dart';

/// Whether [error] is the finalize's refusal of a sale the TSE has not signed.
bool isTseUnsigned(Object error) => _reason(error, DkCode.dkl01) == 'tse_unsigned';

/// #4931 -- whether [error] is a draft's refusal because the TSE is finishing the sale (DKL03, `tse_paying`): its payment
/// was asked, and the basket waits for the outcome or for the sale's cancellation.
bool isTsePaying(Object error) => _reason(error, DkCode.dkl03) == 'tse_paying';

/// #4370 -- whether [error] is the DSFinV-K export's refusal of a period in which a till session is still open (DKL14,
/// `sessions_open`): every till is closed first.
bool isTillSessionsOpen(Object error) => _reason(error, DkCode.dkl14) == 'sessions_open';

/// The reason a refusal of [code] names in its details; null for another refusal.
String? _reason(Object error, String code) {
  if (serverErrorCode(error) != code) return null;
  final raw = serverErrorDetails(error);
  if (raw == null) return null;
  try {
    return JsonReader.of(jsonDecode(raw), context: code).stringOrNull('reason');
  } on FormatException catch (e, st) {
    TraceLogger.instance.warn(
      'money',
      'a TSE refusal carried details that are not its keys',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}
