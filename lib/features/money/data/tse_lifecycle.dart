// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4931 -- a German sale's TSE transaction between its first line and its payment, as the till's client drives it
// through `counter-tse-de`: the draft that starts or changes the sale names its transaction, which is synced at the TSE
// (its start, then each update) without holding up the till; a sale cancelled before its tender, or a basket emptied,
// has its transaction cancelled; a session that closes is followed by the sweep of the transactions waiting for their
// cancellation. A call that fails is logged: the server keeps the transaction open, or marked, until a later call.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/trace/trace_logger.dart';
import 'supabase_counter_till.dart' show tseFunction;

/// What the till's client asks of the TSE for a sale (`counter_tse_lifecycle_v1`).
enum TseLifecycleAction {
  /// Its start, or its update after a change of the basket.
  sync,

  /// The sale cancelled before its tender.
  cancel,

  /// The basket emptied: the sale is cancelled, with that reason.
  emptied,
}

/// Whether the tills of a business may hold sales for the signing service.
typedef SignsSales = bool Function(String workspaceId);

/// Whether the signing service is told of what a till of [workspaceId] left open, by the business's rule [signsSales]: the
/// one answer the close of a session and an emptied basket share. True as long as nobody knows better, also where the rule
/// fails: an open transaction nobody cancels is worse than one call too many, and neither step may fail for it.
bool mayHoldAtTse(SignsSales? signsSales, String workspaceId) {
  try {
    return signsSales?.call(workspaceId) ?? true;
  } on Object catch (e, stack) {
    TraceLogger.instance.warn('money', 'whether the till signs its sales was not known', error: e, stackTrace: stack);
    return true;
  }
}

/// The sale whose transaction a draft's answer asks to sync (its `tse` block); null when the draft names none (no TSE
/// applies, or before #4931).
String? tseSyncOf(Object? draft) {
  if (draft is! Map || draft['tse'] is! Map) return null;
  final tse = JsonReader.of(draft['tse'], context: 'counter_receipt_draft.tse');
  return tse.stringOrNull('action') == TseLifecycleAction.sync.name ? tse.stringOrNull('receipt_id') : null;
}

/// [action] of the sale [receiptId] sent to the TSE, by the cashier's own session.
Future<void> askTseLifecycle(SupabaseClient client, String workspaceId, String receiptId, TseLifecycleAction action) async {
  try {
    await client.functions.invoke(tseFunction, body: {
      'workspace_id': workspaceId,
      'lifecycle': {'receipt_id': receiptId, 'action': action.name},
    });
  } on Object catch (e, stack) {
    TraceLogger.instance.warn('money', 'the TSE was not asked to ${action.name} the sale', error: e, stackTrace: stack);
  }
}

/// The business's transactions waiting for their cancellation, closed at the TSE (after a session closed).
Future<void> sweepTse(SupabaseClient client, String workspaceId) async {
  try {
    await client.functions.invoke(tseFunction, body: {'workspace_id': workspaceId, 'sweep': <String, Object?>{}});
  } on Object catch (e, stack) {
    TraceLogger.instance.warn('money', 'the TSE sweep was not asked', error: e, stackTrace: stack);
  }
}
