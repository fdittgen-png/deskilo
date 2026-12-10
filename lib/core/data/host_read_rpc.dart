// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 -- one personal host read (#2553 `my_reservations_page_v1`, #3634 `my_sessions_page_v1`): the function called
// on the host's own client, a refusal the host raises on purpose typed as the read's refusal, and an answer this app
// cannot read typed as malformed -- never shown as an empty list.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'host_read.dart';

/// [function] called with [params] on [client] and its answer read by [decode]; the host's refusals named by
/// [refusalOf] and an unreadable answer are a [HostReadRefused], anything else is rethrown.
Future<T> hostReadRpc<T>(
  SupabaseClient client,
  String function,
  Map<String, Object?> params, {
  required HostReadFailure? Function(PostgrestException e) refusalOf,
  required T Function(Object? raw) decode,
}) async {
  final Object? raw;
  try {
    // consumer-contract: my_reservations_page_v1, my_sessions_page_v1
    raw = await client.rpc<Object?>(function, params: params);
  } on PostgrestException catch (e, st) {
    // trace-exempt: rethrown typed; the slot says which refusal.
    final failure = refusalOf(e);
    if (failure == null) rethrow;
    Error.throwWithStackTrace(HostReadRefused(failure, detail: e.message), st);
  }
  try {
    return decode(raw);
  } on JsonShapeException catch (e, st) {
    // trace-exempt: rethrown typed; a malformed answer is never shown as empty.
    Error.throwWithStackTrace(HostReadRefused(HostReadFailure.malformed, detail: '$e'), st);
  }
}
