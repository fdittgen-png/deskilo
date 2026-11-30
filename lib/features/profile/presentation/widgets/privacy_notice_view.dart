// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1914 — a published privacy notice, as the server holds it: who the
// controller is, how to reach them, and every recipient with its role,
// purpose, legal basis, region and transfer mechanism. What the operator
// has not recorded reads as "not recorded", never as a guess.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/privacy_notice.dart';

/// #4534 -- how a policy's period reads: its months, or the basis's own term.
String retentionPeriodText(AppLocalizations l10n, int? months) =>
    months == null ? l10n.retentionPolicyNoPeriod : l10n.retentionPolicyMonths(months);

/// #4534 -- the retention a notice states: the period and basis of the policy it names, else its words; null when it states none.
String? _noticeRetentionText(AppLocalizations l10n, PrivacyNotice notice) => switch (notice.retentionPolicy) {
  final p? => l10n.privacyNoticeRetentionPolicy(p.name, retentionPeriodText(l10n, p.periodMonths), p.basis),
  null when notice.retention.trim().isNotEmpty => l10n.privacyNoticeRetentionText(notice.retention.trim()),
  null => null,
};

String _orUnrecorded(AppLocalizations l10n, String value) =>
    value.trim().isEmpty || value.trim().toLowerCase().startsWith('unknown')
    ? (l10n.privacyNoticeNotRecorded)
    : value;

class PrivacyNoticeView extends StatelessWidget {
  const PrivacyNoticeView({
    super.key,
    required this.notice,
    this.showVersion = true,
  });

  final PrivacyNotice notice;

  /// False where the screen prints the version itself.
  final bool showVersion;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      key: ValueKey('privacy-notice-${notice.version}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.privacyNoticeController(
                _orUnrecorded(l10n, notice.controllerName),
                _orUnrecorded(l10n, notice.controllerContact),
              ),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.privacyNoticeRights(
                _orUnrecorded(l10n, notice.rightsContact),
              ),
          style: theme.textTheme.bodyMedium,
        ),
        if (_noticeRetentionText(l10n, notice) case final retention?) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(retention, key: const ValueKey('privacy-notice-retention'), style: theme.textTheme.bodyMedium),
        ],
        for (final r in notice.recipients) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(r.name, style: theme.textTheme.titleSmall),
          Text(
            '${r.purpose} · '
            '${l10n.privacyNoticeRegion(_orUnrecorded(l10n, r.region))} · '
            '${l10n.privacyNoticeTransfer(_orUnrecorded(l10n, r.transferMechanism == 'unknown' ? '' : r.transferMechanism))}',
            style: muted,
          ),
          Text(
            r.essential
                ? (l10n.privacyNoticeEssential)
                : (l10n.privacyNoticeOptional),
            style: muted,
          ),
        ],
        if (showVersion) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.consentVersionNumber(notice.version),
            style: muted,
          ),
        ],
      ],
    );
  }
}
