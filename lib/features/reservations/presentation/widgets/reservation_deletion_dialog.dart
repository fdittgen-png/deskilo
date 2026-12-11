// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';

/// #4815 -- what the request on a booking says: a completed visit is never "cancelled"; it was not used, and the request
/// asks to take it off the bill (#492). A booking not yet over asks for its cancellation.
String removalRequestLabel(AppLocalizations l10n, {required bool completed}) =>
    completed ? l10n.reservationNotUsedRequestButton : l10n.reservationDeleteRequestButton;

/// #492 — the request dialog: explains that an owner/admin validates
/// (forgotten check-in vs unused booking) and takes an optional reason.
/// The reason when the person submits, null when they cancel. It files
/// nothing: the caller does, on the context the booking was shown in (#4157).
Future<String?> askDeletionReason(BuildContext context, {bool completed = false}) async {
  final l10n = context.l10n;
  // Not disposed here: the dialog is still animating out when this returns.
  final reasonController = TextEditingController();
  final confirmed = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(removalRequestLabel(l10n, completed: completed)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.reservationDeleteRequestExplain),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const ValueKey('reservation-delete-reason'),
            controller: reasonController,
            maxLength: TextLimits.reservationDeletionReason,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: l10n.reservationDeleteReasonLabel,
              counterText: '',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('reservation-detail-sheet-cancel'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('reservation-delete-submit'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.reservationDeleteSubmit),
        ),
      ],
    ),
  );
  return confirmed == true ? reasonController.text : null;
}
