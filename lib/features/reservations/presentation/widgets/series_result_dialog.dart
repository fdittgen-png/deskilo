// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/reservation_repository.dart';

/// Outcome of a series booking (spec §5.2): how many instances landed and
/// which dates were skipped (already taken / closed / blocked / over
/// quota). Shared by the Plan tab and the Reserve hub so a series booked
/// from either place reports identically.
Future<void> showSeriesResultDialog(
  BuildContext context,
  SeriesResult result,
) {
  final l10n = context.l10n;
  final dateFormat = appFormatOf(context).dates(DateShape.weekdayMonthDay);
  return showAppDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        l10n.seriesBookedCount(result.booked.length),
      ),
      content: result.skipped.isEmpty
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.seriesSkippedTitle),
                const SizedBox(height: AppSpacing.sm),
                for (final d in result.skipped)
                  Text(dateFormat.format(WorkspaceTime.dateOf(d))),
              ],
            ),
      actions: [
        FilledButton(
          key: const ValueKey('series-result-dialog-ok'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonOk),
        ),
      ],
    ),
  );
}
