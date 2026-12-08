// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4575 -- a discount the server refused beyond the business's limit, put to a supervisor at the till: the cashier picks
// someone who holds approveCounterDiscounts, who types their PIN. Approved, the line keeps its discount and who gave it;
// refused (not allowed, a wrong PIN, too many of them, the sale changed meanwhile), the dialog says so in words and the
// line keeps its price.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/form_scroll.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/counter_till.dart' show TillDraft;
import '../domain/till_discount_approval.dart';
import 'till_session.dart';
import 'till_text.dart';

/// Asks a supervisor to approve line [index]'s discount of [session]; true once approved.
Future<bool> _showTillDiscountApproval(
  BuildContext context, {
  required TillSession session,
  required TillDiscountApprovalPort approvals,
  required int index,
}) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (_) =>
          _ApprovalDialog(session: session, approvals: approvals, index: index),
    ) ??
    false;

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

class _ApprovalDialog extends StatefulWidget {
  const _ApprovalDialog({
    required this.session,
    required this.approvals,
    required this.index,
  });

  final TillSession session;
  final TillDiscountApprovalPort approvals;
  final int index;

  @override
  State<_ApprovalDialog> createState() => _ApprovalDialogState();
}

class _ApprovalDialogState extends State<_ApprovalDialog> {
  late Future<List<TillApprover>> _whom = widget.approvals.approvers(
    widget.session.workspaceId,
  );
  final TextEditingController _pin = TextEditingController();
  TillApprover? _picked;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _approve() async {
    final who = _picked;
    if (who == null || _pin.text.isEmpty || _busy) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      final refused = await approveTillDiscount(
        widget.session,
        widget.approvals,
        widget.index,
        approver: who,
        pin: _pin.text,
      );
      if (refused == null) {
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      error = _refusalText(l10n, refused);
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'till discount approval refused',
        error: e,
        stackTrace: st,
      );
      error = knownRefusalOf(e) == KnownRefusal.counterChanged
          ? l10n.tillDiscountApproveStale
          : tillProblemText(l10n, e);
    }
    if (!mounted) return;
    _pin.clear();
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lines = widget.session.state.value.lines;
    final discount = widget.index < lines.length
        ? lines[widget.index].discount
        : null;
    final number = discount == null ? null : tillDiscountPercent(discount);
    final percent = number == null
        ? ''
        : appFormatOf(context).ratePercent(number);
    return AlertDialog(
      key: const ValueKey('till-discount-approval'),
      title: Text(l10n.tillDiscountApproveTitle(percent)),
      content: FutureBuilder<List<TillApprover>>(
        future: _whom,
        builder: (context, snap) {
          if (snap.hasError) {
            return ReadFailureBanner(
              error: snap.error!,
              onRetry: () => setState(
                () => _whom = widget.approvals.approvers(
                  widget.session.workspaceId,
                ),
              ),
            );
          }
          final whom = snap.data;
          if (whom == null) return const LinearProgressIndicator();
          if (whom.isEmpty) {
            return Text(
              l10n.tillDiscountApproveNobody,
              key: const ValueKey('till-discount-nobody'),
            );
          }
          return FormScroll(
            children: [
              Text(l10n.tillDiscountApprover),
              const FormGap.small(),
              Wrap(
                key: const ValueKey('till-discount-approvers'),
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final a in whom)
                    ChoiceChip(
                      key: ValueKey('till-discount-approver-${a.memberId}'),
                      label: Text(a.name),
                      selected: _picked?.memberId == a.memberId,
                      onSelected: (_) => setState(() => _picked = a),
                    ),
                ],
              ),
              const FormGap(),
              AppTextField(
                key: const ValueKey('till-discount-pin'),
                controller: _pin,
                label: l10n.tillDiscountApprovePin,
                obscureText: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onSubmitted: (_) => _approve(),
              ),
              if (_error case final e?) ...[
                const FormGap.small(),
                Text(
                  e,
                  key: const ValueKey('till-discount-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          );
        },
      ),
      actions: [
        TextButton(
          key: const ValueKey('till-discount-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('till-discount-approve'),
          onPressed: _busy ? null : _approve,
          child: Text(l10n.tillDiscountApproveConfirm),
        ),
      ],
    );
  }
}
