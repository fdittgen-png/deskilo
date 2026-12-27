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

/// What a profile that stays is needed for, as one line.
String profileNeedText(AppLocalizations l10n, ProfileNeed need) => switch (need) {
  ProfileNeed(why: ProfileNeedKind.member, :final business?) => l10n.erasureProfileMember(business),
  ProfileNeed(why: ProfileNeedKind.paused, :final business?) => l10n.erasureProfilePaused(business),
  ProfileNeed(why: ProfileNeedKind.request) => l10n.erasureProfileRequest,
  ProfileNeed(why: ProfileNeedKind.invoices) => l10n.erasureProfileInvoices,
  _ => l10n.erasureProfileOther,
};

/// Under a profile that stays: what needs it, a line each, and when it is cleared.
class _ProfileNeeds extends StatelessWidget {
  const _ProfileNeeds({required this.needs});

  final List<ProfileNeed> needs;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      key: const ValueKey('erasure-profile-needs'),
      padding: const EdgeInsets.only(left: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final text in [for (final need in needs) profileNeedText(l10n, need), l10n.erasureProfileCleared])
            Text(text, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// One part of the preview: its [title] and the [stores] under it, each with how many there are when [count] is set.
class _StoreSection extends StatelessWidget {
  const _StoreSection({required this.title, required this.stores, this.count = true});

  final String title;
  final List<ErasureStore> stores;
  final bool count;

  /// How the line of [store] reads.
  String _line(AppLocalizations l10n, ErasureStore store) {
    final label = erasureStoreLabel(l10n, store.store);
    return count && store.count != null ? '• $label (${store.count})' : '• $label';
  }

  /// The strictest retention among the stores that read as [label]: invoices and ledger are one line.
  RetentionAssessment? _kept(AppLocalizations l10n, List<ErasureStore> shown, String label) => [
    for (final s in shown)
      if (erasureStoreLabel(l10n, s.store) == label) s.retention,
  ].fold<RetentionAssessment?>(null, RetentionAssessment.strictest);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // a store without a count is said to everyone; only a count of none is left out
    final shown = [
      for (final s in stores)
        if (!count || s.count != 0) s,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    final seen = <String>{};
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          for (final s in shown)
            if (seen.add(erasureStoreLabel(l10n, s.store))) ...[
              Text(_line(l10n, s), style: theme.textTheme.bodySmall),
              if (_kept(l10n, shown, erasureStoreLabel(l10n, s.store)) case final a?)
                Padding(
                  padding: const EdgeInsets.only(left: AppSpacing.md),
                  child: Text(
                    retentionAssessmentText(l10n, a, locale),
                    key: ValueKey('erasure-retention-${s.store}'),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              if (s.keptFor.isNotEmpty) _ProfileNeeds(needs: s.keptFor),
            ],
        ],
      ),
    );
  }
}

/// What an erasure does with each store: removed, kept and why, and what lies outside this installation.
class ErasurePreviewView extends StatelessWidget {
  const ErasurePreviewView({super.key, required this.preview});

  final ErasurePreview preview;

  /// The parts under one title.
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      key: const ValueKey('erasure-preview'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.erasurePreviewTitle, style: Theme.of(context).textTheme.titleMedium),
        _StoreSection(title: l10n.erasurePreviewRemoved, stores: [...preview.removed, ...preview.restricted]),
        _StoreSection(title: l10n.erasurePreviewKept, stores: preview.retained),
        _StoreSection(title: l10n.erasurePreviewOutside, stores: preview.pendingExternal, count: false),
      ],
    );
  }
}
