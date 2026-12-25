// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/take_on_failure.dart';

/// The typed failure [error] stands for, whatever a call about a file met.
TakeOnFailure takeOnFailureFrom(Object error) => switch (error) {
  TakeOnFailure() => error,
  _ => switch (appFailureFrom(error)) {
    Refusal(code: DkCode.dkn01 || PgCode.insufficientPrivilege) => const TakeOnNotAllowed(),
    Refusal(code: DkCode.dkg11, :final details) && final failure => _refused(details) ?? TakeOnFailed(failure),
    final TransportFailure failure => TakeOnNotReached(failure),
    final failure => TakeOnFailed(failure),
  },
};

/// The refusal the server wrote as JSON in its [details], or null when it is none this build knows.
TakeOnRefused? _refused(String? details) {
  final Object? decoded;
  try {
    decoded = jsonDecode(details ?? 'null');
  } on FormatException catch (error, stack) {
    TraceLogger.instance.warn('take_on', 'the detail of a refusal was not JSON', error: error, stackTrace: stack);
    return null;
  }
  if (decoded is! Map<String, Object?>) return null;
  final detail = JsonReader.of(decoded, context: DkCode.dkg11);
  final why = TakeOnRefusal.of(detail.stringOrNull('field'), detail.stringOrNull('reason'));
  if (why == null) return null;
  return TakeOnRefused(
    why,
    columns: detail.strings('columns'),
    line: detail.intOrNull('line'),
    rows: detail.intOrNull('rows'),
    max: detail.intOrNull('max'),
  );
}
