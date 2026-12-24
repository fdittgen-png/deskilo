// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1915 — before erasing: what goes, what stays and why, and what lies
// outside this installation. Each store is named in the reader's
// language; the counts are the server's.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/retention_text.dart';
import '../../../../core/vat/retention_assessment.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/rights_request.dart';

/// A store of an erasure preview or a request outcome in the reader's
/// language; a store the app does not know reads as the controller wrote it.
String erasureStoreLabel(AppLocalizations l10n, String store) =>
    switch (ErasureStoreKind.fromWire(store)) {
      ErasureStoreKind.messagesSent => l10n.erasureStoreMessages,
      ErasureStoreKind.customAnswers => l10n.erasureStoreAnswers,
      ErasureStoreKind.absences => l10n.erasureStoreAbsences,
      ErasureStoreKind.profile => l10n.erasureStoreProfile,
      ErasureStoreKind.openReservations => l10n.erasureStoreOpenBookings,
      ErasureStoreKind.invoices || ErasureStoreKind.ledgerEntries => l10n.erasureStoreAccounts,
      ErasureStoreKind.pastReservations => l10n.erasureStorePastBookings,
      ErasureStoreKind.membershipRow => l10n.erasureStoreMembership,
      ErasureStoreKind.customAnswersUnderHold => l10n.erasureStoreHeldAnswers,
      ErasureStoreKind.clientRecords => l10n.erasureStoreClientRecords,
      ErasureStoreKind.employeeBankAccount => l10n.erasureStoreEmployeeBankAccount,
      ErasureStoreKind.employmentTerms => l10n.erasureStoreEmploymentTerms,
      ErasureStoreKind.otherInstallations => l10n.erasureStoreOtherInstallations,
      ErasureStoreKind.deviceCaches => l10n.erasureStoreDeviceCaches,
      ErasureStoreKind.operatorBackups => l10n.erasureStoreBackups,
      ErasureStoreKind.unknown => store,
    };

class ErasurePreviewView extends StatelessWidget {
  const ErasurePreviewView({super.key, required this.preview});

  final ErasurePreview preview;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    Widget section(
      String title,
      List<ErasureStore> stores, {
      bool count = true,
    }) {
      final shown = [
        for (final s in stores)
          // a store without a count is said to everyone; only a count of none is left out
          if (!count || s.count != 0) s,
      ];
      if (shown.isEmpty) return const SizedBox.shrink();
      // Invoices and ledger read as one line, under the stricter of their
      // two retention assessments.
      final seen = <String>{};
      RetentionAssessment? kept(String label) => [
        for (final s in shown)
          if (erasureStoreLabel(l10n, s.store) == label) s.retention,
      ].fold<RetentionAssessment?>(null, RetentionAssessment.strictest);
      final locale = Localizations.localeOf(context).toLanguageTag();
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleSmall),
            for (final s in shown)
              if (seen.add(erasureStoreLabel(l10n, s.store))) ...[
                Text(
                  count && s.count != null
                      ? '• ${erasureStoreLabel(l10n, s.store)} (${s.count})'
                      : '• ${erasureStoreLabel(l10n, s.store)}',
                  style: theme.textTheme.bodySmall,
                ),
                if (kept(erasureStoreLabel(l10n, s.store)) case final a?)
                  Padding(
                    padding: const EdgeInsets.only(left: AppSpacing.md),
                    child: Text(
                      retentionAssessmentText(l10n, a, locale),
                      key: ValueKey('erasure-retention-${s.store}'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ],
          ],
        ),
      );
    }

    return Column(
      key: const ValueKey('erasure-preview'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.erasurePreviewTitle,
          style: theme.textTheme.titleMedium,
        ),
        section(l10n.erasurePreviewRemoved, [
          ...preview.removed,
          ...preview.restricted,
        ]),
        section(l10n.erasurePreviewKept, preview.retained),
        section(
          l10n.erasurePreviewOutside,
          preview.pendingExternal,
          count: false,
        ),
      ],
    );
  }
}
