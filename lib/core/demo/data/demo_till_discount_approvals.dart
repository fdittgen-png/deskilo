// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4575 -- the Demo till's approvals of a discount above the limit, as counter_discount_approve_v1 gives them (1055): a
// supervisor who holds the right and types their PIN approves this sale, this item and at most this percent; a wrong
// PIN is counted, and five of them lock that supervisor's approvals.
import '../../../features/money/domain/till_discount_approval.dart';
import '../../../features/money/domain/till_keypad.dart';
import '../../../features/money/domain/till_line.dart';

class DemoDiscountApprovals {
  DemoDiscountApprovals(this.approvers);

  final List<({TillApprover who, String pin})> approvers;

  /// The Demo's lockout: the default of `security.badge_lockout_failures`.
  static const lockAfter = 5;

  final Map<String, ({String receiptId, String itemId, int percent})> _given =
      {};
  final Map<String, int> _wrong = {};

  List<TillApprover> get whom => [for (final a in approvers) a.who];

  TillApproval approve({
    required String receiptId,
    required String itemId,
    required String percent,
    required String approverMemberId,
    required String pin,
  }) {
    final asked = approvers
        .where((a) => a.who.memberId == approverMemberId)
        .firstOrNull;
    if (asked == null) {
      return const TillApprovalRefused(TillApprovalRefusal.notAllowed);
    }
    if ((_wrong[approverMemberId] ?? 0) >= lockAfter) {
      return const TillApprovalRefused(TillApprovalRefusal.locked);
    }
    if (pin != asked.pin) {
      _wrong[approverMemberId] = (_wrong[approverMemberId] ?? 0) + 1;
      return const TillApprovalRefused(TillApprovalRefusal.wrongPin);
    }
    final id = 'demo-approval-${_given.length + 1}';
    _given[id] = (
      receiptId: receiptId,
      itemId: itemId,
      percent: tillMillionths(percent) ?? 0,
    );
    return TillApproved(id);
  }

  /// Whether [line]'s approval covers its discount in the sale [receiptId].
  bool covers(TillLine line, String receiptId) {
    final given = _given[line.discountApproval];
    final pct = line.discount == null ? null : tillMillionths(line.discount!);
    return given != null &&
        pct != null &&
        given.receiptId == receiptId &&
        given.itemId == line.itemId &&
        given.percent >= pct;
  }
}
