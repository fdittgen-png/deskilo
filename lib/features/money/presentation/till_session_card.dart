// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4185 -- the till session's card payment (the terminal asked, its answer recorded) and the host its offline mode works
// through: a part of till_session.dart, so the session's one queue and state stay its own.
part of 'till_session.dart';

/// The card payment of a [TillSession].
extension TillSessionCard on TillSession {
  /// #4185 -- asks the terminal for the total by card: the server records the authorization (its key is what the
  /// terminal is given), and the till waits for the terminal's answer. A retry after a lost answer goes under the same
  /// request id, so the authorization is recorded once.
  Future<void> payCard() => _serial(() async {
    final draft = _now.draft;
    if (draft == null || !_open) return;
    final total = draft.totals.grossMinor;
    final key = '${draft.receiptId}|${draft.revision}|card:$total';
    final attempt = TillAttempt.again(_cardAttempt, key, _requestIds);
    _cardAttempt = attempt;
    _set(_now.copyWith(problem: () => null));
    try {
      final asked = await port.requestCard(workspaceId, requestId: attempt.requestId, receiptId: draft.receiptId, amountMinor: total).timeout(callTimeout);
      _set(_now.withCard(asked));
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'till card authorization not recorded', error: e, stackTrace: st);
      if (serverAnswered(e)) _cardAttempt = null;
      _set(_now.copyWith(problem: () => e));
    }
  });

  /// #4185 -- the terminal's answer to the card asked: `accepted` makes the sale with it, `refused` leaves the sale to be
  /// paid, `unknown` (no answer, the terminal is off) leaves it waiting in the receipts for someone who may see the
  /// finances. The same answer again goes under the same request id.
  Future<void> cardAnswer(String outcome, {String providerRef = ''}) => _serial(() async {
    final card = _now.card;
    final draft = _now.draft;
    if (card == null || draft == null || _now.cardUnknown || _now.sold != null) return;
    final key = '${card.tenderId}|$outcome|$providerRef';
    final attempt = TillAttempt.again(_answerAttempt, key, _requestIds);
    _answerAttempt = attempt;
    _set(_now.copyWith(problem: () => null));
    try {
      final answer = await port
          .resolveCard(workspaceId, requestId: attempt.requestId, tenderId: card.tenderId, outcome: outcome, providerRef: providerRef)
          .timeout(callTimeout);
      _answerAttempt = null;
      switch (TenderState.of(answer.state)) {
        case TenderState.accepted:
          _givenMinor = draft.totals.grossMinor;
          await _finalize(draft, [TillTender(kind: TenderKind.card.wire, amountMinor: card.amountMinor, tenderId: card.tenderId)]);
        case TenderState.refused:
          _cardAttempt = null;
          _set(_now.withCard(null).copyWith(problem: () => const TillCardDeclined()));
        case TenderState.recorded || TenderState.requested || TenderState.unknown:
          _set(_now.withCardUnknown(value: true));
      }
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'till card answer not recorded', error: e, stackTrace: st);
      if (serverAnswered(e)) _answerAttempt = null;
      _set(_now.copyWith(problem: () => e));
    }
  });
}

/// The session as the offline selling sees it: what the till shows, how an act is run in order, and how the basket is priced again.
class _Host implements TillOfflineHost {
  _Host(this._session);

  final TillSession _session;

  @override
  TillState get current => _session._now;

  @override
  void show(TillState next) => _session._set(next);

  @override
  Future<void> serial(Future<void> Function() work) => _session._serial(work);

  @override
  Future<void> priceAgain() => _session._price(_session._now.lines);

  @override
  TillPort get port => _session.port;

  @override
  String get workspaceId => _session.workspaceId;

  @override
  Duration get callTimeout => _session.callTimeout;
}
