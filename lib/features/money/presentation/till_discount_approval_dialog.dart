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
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/form_scroll.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/till_discount_approval.dart';
import '../domain/till_keypad.dart';
import 'till_session.dart';
import 'till_text.dart';

/// Asks a supervisor to approve line [index]'s discount of [session]; true once approved.
Future<bool> showTillDiscountApproval(
  BuildContext context, {
  required TillSession session,
  required TillDiscountApprovalPort approvals,
  required int index,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) =>
          _ApprovalDialog(session: session, approvals: approvals, index: index),
    ) ??
    false;

/// What a refused approval says.
String tillApprovalRefusalText(AppLocalizations l10n, TillApprovalRefusal r) =>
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
  late final Future<List<TillApprover>> _whom = widget.approvals.approvers(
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
      final refused = await widget.session.approveDiscount(
        widget.index,
        widget.approvals,
        approver: who,
        pin: _pin.text,
      );
      if (refused == null) {
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      error = tillApprovalRefusalText(l10n, refused);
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
    final millionths = discount == null ? null : tillMillionths(discount);
    final percent = millionths == null
        ? ''
        : appFormatOf(context).ratePercent(millionths / 1000000);
    return AlertDialog(
      key: const ValueKey('till-discount-approval'),
      title: Text(l10n.tillDiscountApproveTitle(percent)),
      content: FutureBuilder<List<TillApprover>>(
        future: _whom,
        builder: (context, snap) {
          if (snap.hasError) {
            return Text(
              tillProblemText(l10n, snap.error!),
              key: const ValueKey('till-discount-error'),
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
