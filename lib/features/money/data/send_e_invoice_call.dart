// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart';

/// What the function answered: its HTTP status and body, and where it refused, its words and the trace of the call.
typedef SendEInvoiceAnswer = ({int status, Object? body, String? reason, StackTrace? trace});

/// Asks the function send-e-invoice for the action [body] names and hands back its answer whatever its status; without a
/// network it throws.
Future<SendEInvoiceAnswer> askSendEInvoice(SupabaseClient client, Map<String, Object?> body) async {
  try {
    final response = await client.functions.invoke('send-e-invoice', body: body);
    return (status: response.status, body: response.data as Object?, reason: null, trace: null);
  } on FunctionException catch (e, st) {
    // trace-exempt: an answer, which the caller words or throws on with its trace.
    return (status: e.status, body: e.details as Object?, reason: e.reasonPhrase, trace: st);
  }
}
