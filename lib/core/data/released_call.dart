// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An installation takes its migrations when its operator does, so this app also meets a server from before a function
// it prefers. PostgREST then answers PGRST202, before anything ran.
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../codes/pg_code.dart';
import '../trace/trace_logger.dart';
import 'server_error.dart';

/// The functions each client was already said to be without, so that the trace says it once.
final _missing = Expando<Set<String>>();

/// Answers [call], which calls [function] of [client]'s server; where the server has no such function, answers
/// [released] instead, the call every released app makes.
///
/// Only PGRST202 leads there. A refusal, a gateway's page and a lost answer are passed on: the write may stand, and the
/// released call names no request, so it would make it a second time.
Future<T> callOrReleased<T>(
  SupabaseClient client, {
  required String function,
  required Future<T> Function() call,
  required Future<T> Function() released,
}) async {
  try {
    return await call();
  } on Object catch (e, st) {
    if (serverErrorCode(e) != PgCode.pgrstFunctionNotFound) rethrow;
    if ((_missing[client] ??= {}).add(function)) {
      TraceLogger.instance.log(
        TraceLevel.info,
        'backend',
        'the server has no $function yet: the released call is used',
        stackTrace: st,
      );
    }
    return released();
  }
}
