// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4575 -- a till line's discount above the business's limit, approved at the till: a cashier who holds
// approveCounterDiscounts gives it, any other asks someone who holds it, who types their PIN for this sale (at the
// revision the till shows), this item and at most this percent. The server keeps who approved it on the line.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// Someone a cashier may ask: an active member who holds approveCounterDiscounts.
class TillApprover {
  const TillApprover({required this.memberId, required this.name});

  final String memberId;
  final String name;
}

/// The members `counter_discount_approvers_v1` names, in its order.
List<TillApprover> tillApproversOf(Object? json) => [
  if (json is List)
    for (final e in json)
      if (JsonReader.of(e, context: 'counter_discount_approvers') case final r)
        TillApprover(memberId: r.string('member_id'), name: r.string('name')),
];

/// [discount] (an exact decimal with a point, as a till line holds it) as a number of percent, for display; null when
/// it is not one.
double? tillDiscountPercent(String discount) => double.tryParse(discount);

/// Why a supervisor's approval was refused.
enum TillApprovalRefusal {
  /// The person asked does not hold approveCounterDiscounts.
  notAllowed,

  /// Their PIN is not the one typed.
  wrongPin,

  /// Too many wrong PINs of theirs lately: their approvals wait.
  locked,
}

/// The answer to a supervisor's PIN: an approval the line names, or a refusal.
sealed class TillApproval {
  const TillApproval();
}

final class TillApproved extends TillApproval {
  const TillApproved(this.approvalId);

  final String approvalId;
}

final class TillApprovalRefused extends TillApproval {
  const TillApprovalRefused(this.reason);

  final TillApprovalRefusal reason;
}

/// The answer of `counter_discount_approve_v1`; a refusal it does not name reads as not allowed.
TillApproval tillApprovalOf(Object? json) {
  final r = JsonReader.of(json, context: 'counter_discount_approve');
  if (r.isTrue('ok')) return TillApproved(r.string('approval_id'));
  return TillApprovalRefused(switch (r.stringOrNull('reason')) {
    'wrong_pin' => TillApprovalRefusal.wrongPin,
    'locked' => TillApprovalRefusal.locked,
    _ => TillApprovalRefusal.notAllowed,
  });
}

/// What a supervisor is asked: [percent] off [itemId] in the sale [receiptId] at [revision], by [approverMemberId]
/// with their [pin].
class TillApprovalAsk {
  const TillApprovalAsk({
    required this.receiptId,
    required this.revision,
    required this.itemId,
    required this.percent,
    required this.approverMemberId,
    required this.pin,
  });

  final String receiptId;
  final int revision;
  final String itemId;
  final String percent;
  final String approverMemberId;
  final String pin;
}

/// #4575 -- the till asks for a discount above the limit to be approved.
abstract interface class TillDiscountApprovalPort {
  /// Whom the cashier may ask.
  Future<List<TillApprover>> approvers(String workspaceId);

  /// The supervisor's answer to [ask]. A sale that changed meanwhile is refused as the server refuses it (DKL10).
  Future<TillApproval> approve(String workspaceId, TillApprovalAsk ask);
}
