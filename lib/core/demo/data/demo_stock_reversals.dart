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
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../codes/dk_code.dart';
import '../demo_replay.dart';
import 'demo_sold_parts.dart' show DemoGoodsOut;
import 'demo_stock_ledger.dart';
import 'money/demo_credit_returns.dart' show DemoCreditedBack;

const _owner = 'demo-member-owner';

/// The in-memory returns and counts of the reference business: the rules are the domain ledger's (#4403). A
/// refusal leaves as the server's own (its code and message), as the real adapter reads it.
class DemoStockReversals implements StockReversals {
  DemoStockReversals(this._ledger);

  final DemoStockLedger _ledger;
  StockReversalBook get _book => _ledger.returns;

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
  Future<Map<String, String>> notes(String workspaceId, String movementId) async =>
      _ledger.mine(workspaceId) ? _book.notesOf(movementId) : const {};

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

  /// What the credit note [creditId] brought in on its [lines] that still lies here.
  List<DemoCreditedBack> _creditedOn(String creditId, Set<String> lines) =>
      [for (final p in _ledger.credits.backOf(creditId)) if (lines.contains(p.lineId)) p];

  /// Throws what [missing] says of the first goods the credit note [creditId] brought in on its [lines] that are no longer
  /// all where they came to.
  void checkBack(String creditId, Set<String> lines, {required Exception Function(DemoCreditedBack back) missing}) {
    final asked = <(String, String, String?), ExactQuantity>{};
    for (final p in _creditedOn(creditId, lines)) {
      final m = _ledger.core.movement(p.movementId)!;
      final key = (m.itemId, m.toLocationId, m.lotId);
      final all = asked[key] = (asked[key] ?? ExactQuantity.zero) + p.still;
      if (_ledger.balance(m.itemId, m.toLocationId, lotId: m.lotId) < all) throw missing(p);
    }
  }

  /// Puts what the credit note [creditId] brought in on its [lines] back with the customer, as a correction of its return.
  void putBack(String creditId, Set<String> lines) {
    final parts = _creditedOn(creditId, lines);
    if (parts.isEmpty) return;
    _run(_ledger.workspaceId, DkCode.dkg07, 'a return has lines', (book) => book.makeReturn(
      'credit-gone-$creditId',
      StockReturnKind.correction,
      [
        for (final p in parts)
          (
            lineId: 'gone-${p.movementId}', sourceMovementId: p.movementId, quantity: p.still.text,
            locationId: null, note: '', again: null, //
          ),
      ],
      invoiceId: creditId,
    ));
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
