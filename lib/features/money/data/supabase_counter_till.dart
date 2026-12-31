// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async' show unawaited;

import 'package:meta/meta.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/trace/tse_refusal.dart';
import '../domain/counter_book.dart' show CounterBookTender;
import '../domain/counter_receipt_document.dart';
import '../domain/counter_till.dart';
import '../domain/till_basket.dart' show tillLineIdsFor;
import '../domain/till_sale_cancel.dart';
import 'tse_lifecycle.dart';

/// #4366 -- `counter_readiness_v1`, `counter_receipt_draft_v1` and `counter_receipt_finalize_v1` behind the port; #4185 the
/// card authorization asked of the terminal and its answer (`counter_tender_request_v1`, `counter_tender_resolve_v1`).
/// A refusal is thrown as the server sent it (`knownRefusalText` reads its code); an answer of the wrong shape throws.
/// The table of the counter's receipts, read by this file and by the counter's book.
const String counterReceiptsTable = 'counter_receipts';

/// #4369 -- the edge function that signs a German sale, or a correction (#4611), at the business's TSE.
const String tseFunction = 'counter-tse-de';

class SupabaseCounterTill implements TillPort, TillCopyPort, TillLotsPort, TillStockPort, TillDiscountApprovalPort, TillSaleCancelPort {
  SupabaseCounterTill(this._client, {this.release, this.signsSales});

  final SupabaseClient _client;

  /// #4932 -- the release this app runs, which the commissioning of a release is checked against.
  final Future<String> Function()? release;

  /// The rule by which an emptied basket is told to the signing service, the one of the close ([mayHoldAtTse]); without
  /// one it always is.
  final SignsSales? signsSales;

  /// The sales whose draft named a transaction at the TSE, as long as this till runs: theirs is cancelled whatever
  /// [signsSales] says by then.
  final _startedAtTse = <String>{};

  Future<Object?> _call(String fn, Map<String, Object?> params) async {
    try {
      return await _client.rpc<Object?>(fn, params: params);
    } on PostgrestException catch (e, stack) {
      TraceLogger.instance.warn('money', 'the till was refused: ${e.code}', stackTrace: stack);
      rethrow;
    }
  }

  /// #4184 -- the readiness, each operation with the evidence its registry row names (`counter_country_operations`,
  /// reference data every signed-in person may read). Evidence that cannot be read leaves the operation as the server
  /// answered it: the outcome is the server's either way.
  @override
  Future<TillReadiness> readiness(String workspaceId) async {
    final running = await release?.call() ?? '';
    final readiness = TillReadiness.fromJson(await _call('counter_readiness_v1', {
      'p_workspace_id': workspaceId,
      if (running.isNotEmpty) 'p_release': running,
    }));
    if (readiness.operations.isEmpty) return readiness;
    final Map<String, String> evidence;
    try {
      final rows = await fetchConfigurationList(
        table: 'counter_country_operations',
        build: () => _client
            .from('counter_country_operations')
            .select('operation, evidence')
            .eq('country_code', readiness.country)
            .eq('regime', readiness.fiscalObligation)
            .order('operation', ascending: true),
      );
      evidence = {for (final row in rows) '${row['operation']}': '${row['evidence'] ?? ''}'};
    } on Object catch (e, stack) {
      TraceLogger.instance.warn('money', 'the counter evidence was not read', error: e, stackTrace: stack);
      return readiness;
    }
    return readiness.withOperations([for (final o in readiness.operations) o.withEvidence(evidence[o.operation] ?? '')]);
  }

  /// #4184 -- the frozen document of a finalized receipt, read through the versioned reader (a receipt of another
  /// version is refused, never guessed).
  @override
  Future<int> copy(String workspaceId, {required String requestId, required String receiptId}) async => tillCopyNumberOf(
    await _call('counter_receipt_copy_v1', {'p_workspace_id': workspaceId, 'p_request_id': requestId, 'p_receipt_id': receiptId}),
  );

  /// #4575 (1055).
  @override
  Future<List<TillApprover>> approvers(String workspaceId) async =>
      tillApproversOf(await _call('counter_discount_approvers_v1', {'p_workspace_id': workspaceId}));

  /// #4575 (1055): a wrong PIN, a member without the right or a locked one is an answer; a sale that changed is a refusal.
  @override
  Future<TillApproval> approve(String workspaceId, TillApprovalAsk ask) async => tillApprovalOf(await _call('counter_discount_approve_v1', {
    'p_workspace_id': workspaceId,
    'p_receipt_id': ask.receiptId,
    'p_expected_revision': ask.revision,
    'p_item_id': ask.itemId,
    'p_discount_percent': ask.percent,
    'p_approver_member_id': ask.approverMemberId,
    'p_pin': ask.pin,
  }));

  /// #4520 (1010).
  @override
  Future<Map<String, String>> stockOnKeys(String workspaceId, {String? tillId}) async =>
      tillStockOf(await _call('counter_till_stock_v1', {'p_workspace_id': workspaceId, 'p_till_id': tillId}));

  @override
  Future<List<TillLot>> lots(String workspaceId, String itemId, {String? tillId}) async => tillLotsOf(
    await _call('counter_item_lots_v1', {'p_workspace_id': workspaceId, 'p_item_id': itemId, 'p_till_id': ?tillId}),
  );

  @override
  Future<CounterReceiptDocument> receipt(String workspaceId, String receiptId) async {
    final row = await _client
        .from(counterReceiptsTable)
        .select('frozen, note, finalized_by_member_id, counter_tenders(id, part, kind, amount_minor, state, reconciliation, cash_given_minor, change_minor)')
        .eq('workspace_id', workspaceId)
        .eq('id', receiptId)
        .eq('state', 'finalized')
        .single();
    // #4873 -- the tenders the server keeps for it: what the shared receipt says was paid, given and returned
    final tenders = row['counter_tenders'];
    return CounterReceiptDocument.decode(row['frozen'], note: row['note'] as String? ?? '',
        paid: [if (tenders is List) for (final t in tenders) CounterBookTender.fromJson(t)],
        sellerId: row['finalized_by_member_id'] as String?);
  }

  /// #4931 -- a German sale's transaction follows the basket: the draft that starts or changes it names it, and it is
  /// synced at the TSE without holding up the till. A basket waiting for its payment's outcome has the payment cancelled
  /// at the TSE once, and the draft is sent once more: still refused, that refusal is the answer.
  @override
  Future<TillDraft> draft(String workspaceId, {required String requestId, required List<TillLine> lines, String? receiptId, int? expectedRevision, TillDraftHeader header = const TillDraftHeader()}) async {
    final params = {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_receipt_id': receiptId,
      'p_expected_revision': expectedRevision,
      // #4955 -- each line under an id of this call, which the answer names back
      'p_body': {'lines': _withIds(lines, tillLineIdsFor(requestId, lines.length)), ...header.toJson()},
    };
    Object? out;
    try {
      out = await _call('counter_receipt_draft_v1', params);
    } on Object catch (e, st) {
      if (receiptId == null || !isTsePaying(e)) Error.throwWithStackTrace(e, st);
      await askTseLifecycle(_client, workspaceId, receiptId, TseLifecycleAction.cancel);
      out = await _call('counter_receipt_draft_v1', params);
    }
    final started = tseSyncOf(out);
    if (started != null) {
      _startedAtTse.add(started);
      unawaited(askTseLifecycle(_client, workspaceId, started, TseLifecycleAction.sync));
    }
    return TillDraft.fromJson(out);
  }

  /// #4931 -- the basket emptied: the sale's TSE transaction is cancelled with that reason. A sale whose draft named none is
  /// told only where the close of the session would sweep: a business that signs no sales is asked nothing.
  @override
  Future<void> emptied(String workspaceId, String receiptId) async {
    if (!_startedAtTse.remove(receiptId) && !mayHoldAtTse(signsSales, workspaceId)) return;
    await askTseLifecycle(_client, workspaceId, receiptId, TseLifecycleAction.emptied);
  }

  static List<Map<String, Object?>> _withIds(List<TillLine> lines, List<String>? ids) => [
    for (var i = 0; i < lines.length; i++) {...lines[i].toJson(), 'line_id': ?ids?[i]},
  ];

  /// #4369 -- the finalize; a German sale the TSE has not signed yet is signed once (`counter-tse-de`) and finalized
  /// once more. Still unsigned, the second refusal is the answer: never a loop.
  @override
  Future<TillSold> finalize(String workspaceId, {required String requestId, required String receiptId, required int expectedRevision, required List<TillTender> tenders}) async {
    final params = {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_receipt_id': receiptId,
      'p_expected_revision': expectedRevision,
      'p_tenders': [for (final t in tenders) t.toJson()],
    };
    try {
      return TillSold.fromJson(await _call('counter_receipt_finalize_v1', params));
    } on Object catch (e, st) {
      if (!isTseUnsigned(e)) Error.throwWithStackTrace(e, st);
    }
    await _signAtTse(workspaceId, receiptId, expectedRevision, tenders);
    return TillSold.fromJson(await _call('counter_receipt_finalize_v1', params));
  }

  /// #4369 -- the sale signed by the business's TSE, by the cashier's own session: what the TSE answered is recorded by
  /// the server, signed or failed (the outage procedure); a call that fails is logged and the finalize says the rest.
  Future<void> _signAtTse(String workspaceId, String receiptId, int revision, List<TillTender> tenders) async {
    try {
      await _client.functions.invoke(tseFunction, body: {
        'workspace_id': workspaceId,
        'receipt_id': receiptId,
        'revision': revision,
        'tenders': [for (final t in tenders) {'kind': t.kind, 'amount_minor': t.amountMinor}],
      });
    } on Object catch (e, stack) {
      TraceLogger.instance.warn('money', 'the TSE was not asked to sign the sale', error: e, stackTrace: stack);
    }
  }

  @override
  Future<TillCardAsked> requestCard(String workspaceId, {required String requestId, required String receiptId, required int amountMinor}) async =>
      TillCardAsked.fromJson(await _call('counter_tender_request_v1', {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_receipt_id': receiptId,
        'p_kind': 'card',
        'p_amount_minor': amountMinor,
      }));

  @override
  Future<({String state, String? reconciliation})> resolveCard(String workspaceId, {required String requestId, required String tenderId, required String outcome, String providerRef = ''}) async {
    final out = Map<String, Object?>.from(await _call('counter_tender_resolve_v1', {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_tender_id': tenderId,
      'p_outcome': outcome,
      'p_provider_ref': providerRef,
    }) as Map);
    return (state: '${out['state'] ?? outcome}', reconciliation: out['reconciliation'] as String?);
  }
}

/// The answer of `counter_till_stock_v1`: item id -> quantity, every digit as the server sent it.
@visibleForTesting
Map<String, String> tillStockOf(Object? json) => {
  for (final row in json is List ? json : const <Object?>[])
    if (row is Map && row['item_id'] is String)
      row['item_id'] as String: '${row['quantity'] ?? 0}',
};
