// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A second person at the till: a refund, a payment of an invoice taken back or a cash difference that the business wants
// approved. The server refuses the act once, the till asks someone who holds the right for their PIN, and the same
// request goes again with their approval.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import 'till_discount_approval.dart';

export 'till_discount_approval.dart' show TillApproval, TillApprovalRefusal, TillApprovalRefused, TillApproved, TillApprover;

/// What a second person approves.
enum TillSecondPersonAction {
  /// Money given back: on a correction, or a payment of an invoice taken back.
  refund('refund'),

  /// A till closed with a cash difference.
  cashDifference('cash_difference');

  const TillSecondPersonAction(this.wire);

  /// The name the server knows it by.
  final String wire;
}

/// What the second person is asked: [action] on [subjectId] (the receipt or the session) with [amountMinor] (the money
/// given back, or the counted cash) in the request [requestId].
class TillSecondPersonAsk {
  const TillSecondPersonAsk({
    required this.requestId,
    required this.action,
    required this.subjectId,
    required this.amountMinor,
  });

  final String requestId;
  final TillSecondPersonAction action;
  final String subjectId;
  final int amountMinor;
}

/// One refund or cash difference that would have needed a second person and was decided alone, because nobody else may
/// approve it: the entry of the log (`sole_decision`) as the audit trail tells it.
class TillDecidedAlone {
  const TillDecidedAlone({
    required this.at,
    required this.action,
    required this.reference,
    required this.amountMinor,
    required this.currency,
    required this.memberId,
    this.limitMinor,
  });

  /// The entry whose payload is [payload], made at [at] by [memberId]; null when it is about something else.
  static TillDecidedAlone? of(Object? payload, {required DateTime at, required String memberId}) {
    final r = JsonReader.of(payload, context: 'sole_decision');
    final action = switch (r.stringOr('what')) {
      'till_refund' => TillSecondPersonAction.refund,
      'cash_difference' => TillSecondPersonAction.cashDifference,
      _ => null,
    };
    if (action == null) return null;
    return TillDecidedAlone(
      at: at,
      action: action,
      reference: r.stringOr('reference'),
      amountMinor: r.intOrNull('amount_cents') ?? 0,
      currency: r.stringOr('currency'),
      memberId: memberId,
      limitMinor: r.intOrNull('limit_cents'),
    );
  }

  final DateTime at;
  final TillSecondPersonAction action;

  /// The number of the receipt, or the name of the till.
  final String reference;

  /// The money given back, or the difference with its sign.
  final int amountMinor;
  final String currency;
  final String memberId;

  /// The limit it was above; null when every one needs a second person.
  final int? limitMinor;
}

/// Who may approve at the till, and their answer.
abstract interface class TillSecondPersonPort {
  /// Whom the till may ask for [action]: never the person who asks.
  Future<List<TillApprover>> secondPersons(String workspaceId, TillSecondPersonAction action);

  /// What the only holder of the right decided alone at the till from [from] until before [until], the earliest first.
  Future<List<TillDecidedAlone>> decidedAlone(String workspaceId, {required DateTime from, required DateTime until});

  /// The answer of the member [approverMemberId] with their [pin] to [ask].
  Future<TillApproval> approveSecond(
    String workspaceId,
    TillSecondPersonAsk ask, {
    required String approverMemberId,
    required String pin,
  });
}
