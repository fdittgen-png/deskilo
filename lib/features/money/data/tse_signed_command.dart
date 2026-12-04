// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4611, #4614 -- a command a German till sends that the TSE has not signed yet (a correction, a refund, cash paid in or
// out): the TSE is asked once through `counter-tse-de`, by the cashier's own session, and the command is sent once more
// with the same request. Still unsigned, the second refusal is the answer: one call, one retry, never a loop.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/trace/trace_logger.dart';
import '../../../core/trace/tse_refusal.dart';
import 'supabase_counter_till.dart' show tseFunction;

/// [command] sent; refused as unsigned by the TSE, [ask] (the function's body after the workspace) is sent to the TSE
/// once and [command] once more. [what] names the movement in the trace.
Future<T> tseSignedCommand<T>(
  SupabaseClient client,
  String workspaceId, {
  required Future<T> Function() command,
  required Map<String, Object?> ask,
  required String what,
}) async {
  try {
    return await command();
  } on Object catch (e, st) {
    if (!isTseUnsigned(e)) Error.throwWithStackTrace(e, st);
  }
  try {
    await client.functions.invoke(
      tseFunction,
      body: {'workspace_id': workspaceId, ...ask},
    );
  } on Object catch (e, stack) {
    // the command says the rest: signed or failed, it goes through; else its refusal is the answer
    TraceLogger.instance.warn(
      'money',
      'the TSE was not asked to sign $what',
      error: e,
      stackTrace: stack,
    );
  }
  return command();
}
