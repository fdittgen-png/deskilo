// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4575 -- the Demo till's approvals of a discount above the limit, as counter_discount_approve_v1 gives them (1055): a
// supervisor who holds the right and types their PIN approves this sale at the revision the till shows, this item, at
// most this percent and the quantity the sale held of it; a wrong PIN is counted, and five of them lock that
// supervisor's approvals.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/till_discount_approval.dart';
import '../../../features/money/domain/till_keypad.dart';
import '../../../features/money/domain/till_line.dart';
import '../../codes/dk_code.dart';
import 'demo_till_parts.dart';

/// Whom the Demo cashier may ask, each with the PIN that approves.
typedef DemoApprover = ({TillApprover who, String pin});

/// The approvals a Demo till gives: its pricing's approvers and, as the till drafts its sales, the revision of each.
mixin DemoTillApprovals implements TillDiscountApprovalPort {
  DemoTillPricing get pricing;

  /// The Demo's lockout: the default of `security.badge_lockout_failures`.
  static const lockAfter = 5;

  final Map<String, int> _revisions = {};
  final Map<String, ({String receiptId, String itemId, int percent})> _given =
      {};
  final Map<String, int> _wrong = {};

  /// [revision], drafted for the sale [receiptId]: what an approval of it must name.
  int demoDrafted(String receiptId, int revision) =>
      _revisions[receiptId] = revision;

  @override
  Future<List<TillApprover>> approvers(String workspaceId) async => [
    for (final a in pricing.approvers) a.who,
  ];

  @override
  Future<TillApproval> approve(String workspaceId, TillApprovalAsk ask) async {
    if (_revisions[ask.receiptId] != ask.revision) {
      throw const PostgrestException(
        message: 'this receipt changed meanwhile',
        code: DkCode.dkl10,
      );
    }
    final asked = pricing.approvers
        .where((a) => a.who.memberId == ask.approverMemberId)
        .firstOrNull;
    if (asked == null) {
      return const TillApprovalRefused(TillApprovalRefusal.notAllowed);
    }
    if ((_wrong[ask.approverMemberId] ?? 0) >= lockAfter) {
      return const TillApprovalRefused(TillApprovalRefusal.locked);
    }
    if (ask.pin != asked.pin) {
      _wrong[ask.approverMemberId] = (_wrong[ask.approverMemberId] ?? 0) + 1;
      return const TillApprovalRefused(TillApprovalRefusal.wrongPin);
    }
    final id = 'demo-approval-${_given.length + 1}';
    _given[id] = (
      receiptId: ask.receiptId,
      itemId: ask.itemId,
      percent: tillMillionths(ask.percent) ?? 0,
    );
    return TillApproved(id);
  }

  /// Whether [line]'s approval covers its discount in the sale [receiptId].
  bool demoApprovalCovers(TillLine line, String receiptId) {
    final given = _given[line.discountApproval];
    final pct = line.discount == null ? null : tillMillionths(line.discount!);
    return given != null &&
        pct != null &&
        given.receiptId == receiptId &&
        given.itemId == line.itemId &&
        given.percent >= pct;
  }
}
