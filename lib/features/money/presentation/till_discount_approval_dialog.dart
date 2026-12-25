// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4575 -- a discount the server refused beyond the business's limit, put to a supervisor at the till: the cashier picks
// someone who holds approveCounterDiscounts, who types their PIN. Approved, the line keeps its discount and who gave it;
// refused (not allowed, a wrong PIN, too many of them, the sale changed meanwhile), the dialog says so in words and the
// line keeps its price.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/counter_till.dart' show TillDraft;
import '../domain/till_discount_approval.dart';
import 'till_pin_dialog.dart';
import 'till_session.dart';
import 'till_text.dart';

/// Asks a supervisor to approve line [index]'s discount of [session]; true once approved.
Future<bool> _showTillDiscountApproval(
  BuildContext context, {
  required TillSession session,
  required TillDiscountApprovalPort approvals,
  required int index,
}) {
  final l10n = context.l10n;
  final number = tillDiscountPercent(session.state.value.lines[index].discount!);
  return showTillPinDialog(
    context,
    TillPinAsk(
      name: 'till-discount',
      title: l10n.tillDiscountApproveTitle(number == null ? '' : appFormatOf(context).ratePercent(number)),
      who: l10n.tillDiscountApprover,
      nobody: l10n.tillDiscountApproveNobody,
      approvers: () => approvals.approvers(session.workspaceId),
      approve: (who, pin) async {
        try {
          final refused = await approveTillDiscount(session, approvals, index, approver: who, pin: pin);
          return refused == null ? null : _refusalText(l10n, refused);
        } on Object catch (e, st) {
          TraceLogger.instance.warn('money', 'till discount approval refused', error: e, stackTrace: st);
          return knownRefusalOf(e) == KnownRefusal.counterChanged ? l10n.tillDiscountApproveStale : tillProblemText(l10n, e);
        }
      },
    ),
  );
}

/// #4575 -- the last discounted line of [session], put to a supervisor (again, when its quantity grew past what was
/// approved).
Future<void> askTillDiscountApproval(
  BuildContext context,
  TillSession session,
  TillDiscountApprovalPort approvals,
) async {
  final index = session.state.value.lines.lastIndexWhere(
    (l) => l.discount != null,
  );
  if (_askable(session, index) == null) return;
  await _showTillDiscountApproval(
    context,
    session: session,
    approvals: approvals,
    index: index,
  );
}

/// The draft an approval of line [index] names (the sale the server last priced, at its revision), or null when the
/// line has no discount or the basket can no longer change.
TillDraft? _askable(TillSession s, int index) {
  final now = s.state.value;
  final open = now.sold == null && !now.unconfirmed && now.card == null;
  final discounted =
      index >= 0 &&
      index < now.lines.length &&
      now.lines[index].discount != null;
  return open && discounted ? s.lastDraft : null;
}

/// Line [index]'s discount, beyond the business's limit, approved by [approver] with their [pin] for the sale as the
/// server last priced it: the approval rides on the line and the basket is priced again. Null once approved; otherwise
/// why not (a sale that changed meanwhile throws, as the server refuses it).
@visibleForTesting
Future<TillApprovalRefusal?> approveTillDiscount(
  TillSession s,
  TillDiscountApprovalPort approvals,
  int index, {
  required TillApprover approver,
  required String pin,
}) async {
  final last = _askable(s, index);
  if (last == null) return TillApprovalRefusal.notAllowed;
  final line = s.state.value.lines[index];
  final ask = TillApprovalAsk(
    receiptId: last.receiptId,
    revision: last.revision,
    itemId: line.itemId,
    percent: line.discount!,
    approverMemberId: approver.memberId,
    pin: pin,
  );
  switch (await approvals.approve(s.workspaceId, ask).timeout(s.callTimeout)) {
    case TillApprovalRefused(:final reason):
      return reason;
    case TillApproved(:final approvalId):
      await s.setPricing(
        index,
        discount: line.discount,
        approval: (id: approvalId, by: approver.name),
      );
      return null;
  }
}

/// What a refused approval says.
String _refusalText(AppLocalizations l10n, TillApprovalRefusal r) =>
    switch (r) {
      TillApprovalRefusal.notAllowed => l10n.tillDiscountApproveNotAllowed,
      TillApprovalRefusal.wrongPin => l10n.tillDiscountApproveWrongPin,
      TillApprovalRefusal.locked => l10n.tillDiscountApproveLocked,
    };
