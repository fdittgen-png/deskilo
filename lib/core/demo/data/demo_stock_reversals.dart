// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4172 (B) -- the Demo's returns, corrections and counts, behind the same
// port as the server's and on the Demo's ONE ledger: a part of a sale comes
// back from the customer to a real place (#4173), a part of a delivery goes
// back to its supplier or is undone by a correction, each bounded by the
// movement it reverses; a count records what was observed and waits for an
// approval, which applies exactly its difference and only if the stock has not
// moved since. A logical return or count sent again answers what it recorded;
// other content under the same identity is refused. What a command refuses, it
// refuses whole and moves nothing. Nothing leaves the process.
import 'package:deskilo/features/stock/domain/stock_reversal_book.dart';
import 'package:deskilo/features/stock/domain/stock_reversals.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../codes/dk_code.dart';
import '../demo_replay.dart';
import 'demo_stock_ledger.dart';

const _owner = 'demo-member-owner';

/// A movement that brought goods to a customer: the place they left, when, and what of it is still there.
typedef DemoGoodsOut = ({String movementId, String from, DateTime at, ExactQuantity left});

/// The in-memory returns and counts of the reference business: the rules are the domain ledger's (#4403). A
/// refusal leaves as the server's own (its code and message), as the real adapter reads it.
class DemoStockReversals implements StockReversals {
  DemoStockReversals(this._ledger) : _book = StockReversalBook(_ledger.core) {
    _ledger
      ..reversedOf = _book.backOf
      ..againOf = (id) => _book.backOf(id, again: true);
  }

  final DemoStockLedger _ledger;
  final StockReversalBook _book;

  /// Takes from whoever keeps the deliveries what may be sent again: whether the goods of a movement [may], how much [room]
  /// its buyer left by what it accepted, and which movements go only [together]. What is not given stays as it was.
  void goodsGoAgain({
    bool Function(String movementId)? may,
    ExactQuantity? Function(String movementId)? room,
    Set<String> Function(String movementId)? together,
  }) => _book
    ..mayGoAgain = may ?? _book.mayGoAgain
    ..againRoom = room ?? _book.againRoom
    ..againTogether = together ?? _book.againTogether;

  final _answers = Replay<StockReturnResult>();

  T _run<T>(String workspaceId, String code, String message, T Function(StockReversalBook book) run) {
    if (!_ledger.mine(workspaceId)) throw PostgrestException(message: message, code: code);
    try {
      return run(_book);
    } on StockCodeRefused catch (e, st) {
      Error.throwWithStackTrace(PostgrestException(message: e.message, code: e.code, details: e.details), st);
    }
  }

  @override
  Future<Map<String, StockReversible>> reversible(String workspaceId, List<String> movementIds) async =>
      _ledger.mine(workspaceId) ? _book.reversible(movementIds) : const {};

  @override
  Future<StockReturnResult> makeReturn(
    String workspaceId,
    String returnId,
    StockReturnKind kind,
    List<StockReturnLineDraft> lines,
    String requestId, {
    DateTime? occurredAt,
  }) async {
    final made = _answers.onceSync(
      requestId,
      () => _run(
        workspaceId,
        DkCode.dkg07,
        'a return has lines',
        (book) => book.makeReturn(returnId, kind, lines, at: occurredAt),
      ),
    );
    await _ledger.onBack?.call();
    return made;
  }

  /// What of the movement [id] is still out, less [other] that came back beside this book, and of the movements by
  /// which a corrected return put its goods back with the customer.
  List<DemoGoodsOut> stillOut(String id, {ExactQuantity? other}) {
    final moved = _ledger.core.movement(id), known = _book.reversible([id])[id];
    if (moved == null || known == null) return const [];
    final left = known.remaining - (other ?? ExactQuantity.zero);
    final back = _book.reversible([for (final r in known.reversals) r.movementId]).values;
    return [
      if (left > ExactQuantity.zero) (movementId: id, from: moved.fromLocationId, at: moved.occurredAt, left: left),
      for (final r in back.expand((b) => b.reversals))
        if (r.kind == StockReturnKind.correction.wire) ...stillOut(r.movementId),
    ];
  }

  /// Brings [parts] of the goods of [invoiceId] back, to [to] or each to the place it left, as the one return [id].
  Future<void> bringBack(String invoiceId, String id, List<DemoGoodsOut> parts, {String? to}) async {
    if (parts.isEmpty) return;
    _run(_ledger.workspaceId, DkCode.dkg07, 'a return has lines', (book) => book.makeReturn(
      id,
      StockReturnKind.customer,
      [
        for (final p in parts)
          (
            lineId: '$id-${p.movementId}',
            sourceMovementId: p.movementId,
            quantity: p.left.text,
            locationId: to ?? p.from,
            note: '',
            again: null,
          ),
      ],
      invoiceId: invoiceId,
    ));
    await _ledger.onBack?.call();
  }

  @override
  Future<List<StockCountRow>> counts(String workspaceId) async => _ledger.mine(workspaceId) ? _book.counts : const [];

  @override
  Future<void> recordCount(String workspaceId, StockCountDraft draft) async =>
      _run(workspaceId, DkCode.dkg07, 'a count has an identity and a scope', (book) => book.recordCount(draft, author: _owner));

  @override
  Future<void> decideCount(
    String workspaceId,
    String countId,
    StockCountDecision decision,
    String requestId, {
    String note = '',
  }) async =>
      _run(workspaceId, DkCode.dkg04, 'not a count of this business', (book) => book.decideCount(countId, decision, decider: _owner));
}
