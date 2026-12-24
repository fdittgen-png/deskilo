// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4968 -- releases a supplier's payable held for a variance: the person who approves expenses states why, and the
// server opens it to its payments (release_purchase_hold_v1, 1152).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/purchase.dart';
import '../../providers/purchase_providers.dart';

/// Releases [claim], held for a variance. True once the server has it.
Future<bool?> showReleaseDialog(
  BuildContext context,
  String workspaceId,
  PurchaseObligation claim,
) => showAppDialog<bool>(
  context: context,
  builder: (_) => _ReleaseDialog(workspaceId: workspaceId, claim: claim),
);

class _ReleaseDialog extends ConsumerStatefulWidget {
  const _ReleaseDialog({required this.workspaceId, required this.claim});

  final String workspaceId;
  final PurchaseObligation claim;

  @override
  ConsumerState<_ReleaseDialog> createState() => _ReleaseDialogState();
}

class _ReleaseDialogState extends ConsumerState<_ReleaseDialog> {
  final _reason = TextEditingController();
  var _invalid = false;
  String? _attemptedReason;
  var _requestId = newRequestId();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final reason = _reason.text.trim();
    if (reason.isEmpty) {
      setState(() => _invalid = true);
      return;
    }
    setState(() => _invalid = false);
    // the same words retried answer once; other words are another request
    if (_attemptedReason != reason) _requestId = newRequestId();
    _attemptedReason = reason;
    final navigator = Navigator.of(context);
    final id = _requestId;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'held payable release failed',
      requestId: id,
      errorText: context.l10n.purchasesReleaseRefused,
      action: () async {
        await ref
            .read(purchaseCommandProvider)
            .release(widget.workspaceId, widget.claim, reason: reason, requestId: id);
      },
    );
    if (ok && mounted) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.purchasesReleaseTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.md,
        children: [
          Text(
            l10n.purchasesReleaseWhole(
              appFormatOf(context).moneyIn(widget.claim.currency).formatMinor(widget.claim.remainingCents),
            ),
          ),
          AppTextField(
            key: const ValueKey('release-reason'),
            controller: _reason,
            label: l10n.purchasesReleaseReason,
            maxLength: TextLimits.purchaseHoldReleaseReason,
            error: _invalid ? l10n.purchasesReleaseReasonNeeded : null,
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('release-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('release-save'),
          onPressed: _save,
          child: Text(l10n.purchasesReleaseAction),
        ),
      ],
    );
  }
}
