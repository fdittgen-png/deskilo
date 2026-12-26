// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoice that takes a deposit off and therefore keeps its deposit invoice, or a credit note, as it is. The server
// names it on crediting (DKI01 `deposit_deducted:<number>`) and on marking void (DKI04, among other reasons).
import 'dart:convert';

import '../../../core/codes/dk_code.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';

/// The prefix of the detail that names the invoice on crediting.
const _deducted = 'deposit_deducted:';

/// The number of the document [refusal] names as reckoning with this one. Null for any other refusal, and when no number
/// came: the person then reads the general message.
String? depositDeductedBy(Refusal refusal) {
  final details = refusal.details ?? '';
  final number = switch (refusal.code) {
    DkCode.dki01 when details.startsWith(_deducted) => details.substring(_deducted.length).trim(),
    DkCode.dki04 => _voidNumber(details),
    _ => null,
  };
  return number == null || number.isEmpty ? null : number;
}

/// The number in the [details] of a refused void whose reason is a deposit; null for any other reason.
String? _voidNumber(String details) {
  if (details.isEmpty) return null;
  final Object? said;
  try {
    said = jsonDecode(details);
  } on FormatException catch (e, st) {
    TraceLogger.instance.log(
      TraceLevel.debug,
      'money',
      'the detail of a refused void was not read',
      error: e,
      stackTrace: st,
    );
    return null;
  }
  return said is Map && said['reason'] == 'deposit_deducted' && said['number'] is String ? said['number'] as String : null;
}
