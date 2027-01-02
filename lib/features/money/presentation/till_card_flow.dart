// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4185 -- the till's card payment: the terminal is asked for the total (the server records the authorization under a
// request id of its own), and the terminal's answer is recorded; an accepted card makes the sale. A retry after a lost
// answer goes under the same request id, so nothing is recorded twice. The session runs each act in its own queue.
import '../../../core/backend/sent_requests.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/counter_book.dart' show TenderKind, TenderState;
import '../domain/counter_till.dart';
import '../domain/till_attempt.dart';
import 'till_state.dart';

/// The session as its card payment sees it.
abstract interface class TillCardHost {
  TillState get current;
  void show(TillState next);

  /// Whether the basket is still open to pay: no sale made, none waiting to be confirmed, no card asked.
  bool get open;
  TillPort get port;
  String get workspaceId;
  Duration get callTimeout;

  /// A new request id.
  String requestId();

  /// Makes the sale of [draft] with [tender], which pays all that its vouchers leave.
  Future<void> sellBy(TillDraft draft, TillTender tender);
}

/// The card payment of one till session: the authorization asked and the answer recorded, each under its request id.
class TillCardFlow {
  TillCardFlow(this._host);

  final TillCardHost _host;
  TillAttempt? _cardAttempt;
  TillAttempt? _answerAttempt;

  /// Which calls had an answer that did not come.
  final _sent = SentRequests();

  /// The next customer: no attempt is kept.
  void clear() {
    _cardAttempt = null;
    _answerAttempt = null;
  }

  /// #4185 -- asks the terminal for the total by card, less what vouchers pay: the server records the authorization (its key is what the
  /// terminal is given), and the till waits for the terminal's answer. A retry after a lost answer goes under the same
  /// request id, so the authorization is recorded once.
  Future<void> ask() async {
    final draft = _host.current.draft;
    final total = _host.current.toPayMinor;
    if (draft == null || total == null || !_host.open) return;
    final key = '${draft.receiptId}|${draft.revision}|card:$total';
    final attempt = TillAttempt.again(_cardAttempt, key, _host.requestId);
    _cardAttempt = attempt;
    _host.show(_host.current.copyWith(problem: () => null));
    try {
      final asked = await _host.port
          .requestCard(
            _host.workspaceId,
            requestId: attempt.requestId,
            receiptId: draft.receiptId,
            amountMinor: total,
          )
          .timeout(_host.callTimeout);
      _host.show(_host.current.withCard(asked));
    } on Object catch (e, st) {
      TraceLogger.instance.error(
        'money',
        'till card authorization not recorded',
        error: e,
        stackTrace: st,
      );
      final said = _sent.answer(attempt.requestId, e);
      if (serverAnswered(said)) _cardAttempt = null;
      _host.show(_host.current.copyWith(problem: () => said));
    }
  }

  /// #4185 -- the terminal's answer to the card asked: `accepted` makes the sale with it, `refused` leaves the sale to be
  /// paid, `unknown` (no answer, the terminal is off) leaves it waiting in the receipts for someone who may see the
  /// finances. The same answer again goes under the same request id.
  Future<void> answer(String outcome, {String providerRef = ''}) async {
    final card = _host.current.card;
    final draft = _host.current.draft;
    if (card == null ||
        draft == null ||
        _host.current.cardUnknown ||
        _host.current.cardPaid ||
        _host.current.sold != null) {
      return;
    }
    final key = '${card.tenderId}|$outcome|$providerRef';
    final attempt = TillAttempt.again(_answerAttempt, key, _host.requestId);
    _answerAttempt = attempt;
    _host.show(_host.current.copyWith(problem: () => null));
    try {
      final answer = await _host.port
          .resolveCard(
            _host.workspaceId,
            requestId: attempt.requestId,
            tenderId: card.tenderId,
            outcome: outcome,
            providerRef: providerRef,
          )
          .timeout(_host.callTimeout);
      _answerAttempt = null;
      switch (TenderState.of(answer.state)) {
        case TenderState.accepted:
          _host.show(_host.current.withCardPaid(value: true));
          await _host.sellBy(
            draft,
            TillTender(
              kind: TenderKind.card.wire,
              amountMinor: card.amountMinor,
              tenderId: card.tenderId,
            ),
          );
        case TenderState.refused:
          _cardAttempt = null;
          _host.show(
            _host.current
                .withCard(null)
                .copyWith(problem: () => const TillCardDeclined()),
          );
        case TenderState.recorded ||
            TenderState.requested ||
            TenderState.unknown:
          _host.show(_host.current.withCardUnknown(value: true));
      }
    } on Object catch (e, st) {
      TraceLogger.instance.error(
        'money',
        'till card answer not recorded',
        error: e,
        stackTrace: st,
      );
      final said = _sent.answer(attempt.requestId, e);
      if (serverAnswered(said)) _answerAttempt = null;
      _host.show(_host.current.copyWith(problem: () => said));
    }
  }
}
