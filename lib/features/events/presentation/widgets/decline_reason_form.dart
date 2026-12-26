// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a decline: offered wherever a request of any kind is declined, and never demanded.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_text_field.dart';

/// Asks why a request is declined, with the button that declines it; without words it is declined all the same. What was
/// written stays while the answer is on its way, and after a refusal.
class DeclineReasonForm extends StatefulWidget {
  const DeclineReasonForm({super.key, required this.busy, required this.onDecline, required this.onCancel});

  /// Whether the answer is on its way: the buttons wait for it.
  final bool busy;

  /// Declines the request with the words, which are empty when none were written.
  final void Function(String reason) onDecline;

  /// Goes back to the request, which keeps waiting.
  final VoidCallback onCancel;

  @override
  State<DeclineReasonForm> createState() => _DeclineReasonFormState();
}

class _DeclineReasonFormState extends State<DeclineReasonForm> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.sm,
      children: [
        AppTextField(
          key: const ValueKey('decline-reason'),
          controller: _reason,
          autofocus: true,
          label: l10n.reservationDeleteReasonLabel,
          helper: l10n.declineReasonHelp,
          maxLength: TextLimits.declineReason,
          maxLines: null,
          textCapitalization: TextCapitalization.sentences,
        ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpacing.sm,
          children: [
            TextButton(
              key: const ValueKey('decline-cancel'),
              onPressed: widget.busy ? null : widget.onCancel,
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              key: const ValueKey('decline-send'),
              style: FilledButton.styleFrom(backgroundColor: colors.error, foregroundColor: colors.onError),
              onPressed: widget.busy ? null : () => widget.onDecline(_reason.text.trim()),
              child: Text(l10n.eventReject),
            ),
          ],
        ),
      ],
    );
  }
}
