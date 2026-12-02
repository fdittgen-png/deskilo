// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1922 — the reminders of an invoice and what is actually known about
// their delivery. "Shared by the sender" is the sender's own statement,
// "accepted by the push service" is not proof anyone read it, and an
// unanswered push says so instead of pretending. Nothing here is about
// payment.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/reminder_evidence.dart';
import '../../providers/reminder_evidence_providers.dart';

/// [email]: the reminder left by e-mail (#3673), so its provider is the
/// e-mail provider and a confirmation is a person's.
@visibleForTesting
String reminderStatusLabel(
  AppLocalizations l10n,
  ReminderDelivery status, {
  bool email = false,
}) =>
    switch (status) {
      ReminderDelivery.providerAccepted when email => l10n.reminderStatusEmailAccepted,
      ReminderDelivery.unanswered when email => l10n.reminderStatusEmailUnknown,
      ReminderDelivery.declaredDelivered when email => l10n.reminderStatusEmailDeclared,
      ReminderDelivery.prepared => l10n.reminderStatusPrepared,
      ReminderDelivery.queued => l10n.reminderStatusQueued,
      ReminderDelivery.providerAccepted => l10n.reminderStatusAccepted,
      ReminderDelivery.declaredDelivered => l10n.reminderStatusDeclared,
      ReminderDelivery.failed => l10n.reminderStatusFailed,
      ReminderDelivery.unanswered => l10n.reminderStatusUnknown,
      ReminderDelivery.legacy => l10n.reminderStatusLegacy,
    };

String _reminderOriginLabel(AppLocalizations l10n, ReminderOrigin origin) =>
    switch (origin) {
      ReminderOrigin.manual => l10n.reminderOriginManual,
      ReminderOrigin.automatic => l10n.reminderOriginAutomatic,
      ReminderOrigin.legacy => l10n.reminderOriginLegacy,
    };

/// The reminder history of [invoiceId]; nothing when it has none.
class ReminderEvidenceList extends ConsumerWidget {
  const ReminderEvidenceList({super.key, required this.invoiceId});

  final String invoiceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final evidence = ref.watch(reminderEvidenceProvider(invoiceId)).value;
    if (evidence == null || evidence.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final date = appFormatOf(context).dates(DateShape.date);
    return Column(
      key: const ValueKey('invoice-reminder-evidence'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.reminderHistoryTitle,
                style: theme.textTheme.titleSmall,
              ),
            ),
            IconButton(
              key: const ValueKey('invoice-reminder-evidence-refresh'),
              tooltip: l10n.reminderHistoryRefresh,
              icon: const Icon(Icons.refresh),
              onPressed: () =>
                  ref.invalidate(reminderEvidenceProvider(invoiceId)),
            ),
          ],
        ),
        for (final ReminderEvidence item in evidence)
          Padding(
            key: ValueKey('invoice-reminder-evidence-${item.intentId}'),
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              '${l10n.reminderHistoryLine(item.level, _reminderOriginLabel(l10n, item.preparedBy), date.format(item.preparedAt))}\n'
              '${reminderStatusLabel(l10n, item.delivery, email: item.sentByEmail)}',
              style: theme.textTheme.bodySmall,
            ),
          ),
        const Divider(height: AppSpacing.xl),
      ],
    );
  }
}
