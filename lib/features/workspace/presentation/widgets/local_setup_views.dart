// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/domain/workspace_event.dart';
import '../../../events/presentation/event_labels.dart';
import '../../domain/local_setup.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_readiness.dart';
import '../../providers/local_setup_providers.dart';
import '../../providers/workspace_providers.dart';
import '../setup_step_words.dart';
import 'setup_resume_banner.dart';
import 'workspace_readiness_card.dart';

/// #1657 — a validation event type, as its label, from its stored word.
String eventTypeWord(AppLocalizations l10n, String dbName) =>
    eventTypeLabel(l10n, EventType.fromDb(dbName));

/// What [slot] asks for, in words, with the names of the rows it is about.
String localSlotLabel(AppLocalizations l10n, LocalSlot slot) =>
    switch (slot.kind) {
      LocalSlotKind.legalIdentity =>
        l10n.localSlotLegalIdentity,
      LocalSlotKind.paymentDetails =>
        l10n.localSlotPaymentDetails,
      LocalSlotKind.paymentProvider =>
        l10n.localSlotPaymentProvider,
      LocalSlotKind.einvoicePlatform =>
        l10n.localSlotEinvoicePlatform,
      LocalSlotKind.site => l10n.localSlotSite,
      LocalSlotKind.namedValidators => l10n.localSlotNamedValidators(
              eventTypeLabel(l10n, EventType.fromDb(slot.eventType ?? ''))),
      LocalSlotKind.classTeacher => slot.appointments
          ? l10n.localSlotWhoTreats(slot.names.join(', '))
          : l10n.localSlotClassTeacher(slot.names.join(', ')),
      LocalSlotKind.prices => slot.currency.isEmpty
          ? l10n.localSlotPricesToSet(slot.names.join(', '))
          : l10n.localSlotPrices(slot.currency, slot.names.join(', ')),
      LocalSlotKind.goalPiece => setupGoalLacksWords(l10n, slot.piece!),
      LocalSlotKind.unknown => '',
    };

/// [needs] with the prices of one currency as one entry that names them all: at the creation nobody goes to their pages yet.
List<LocalSlot> _pricesTogether(List<LocalSlot> needs) {
  final out = <LocalSlot>[];
  for (final need in needs) {
    final at = need.kind == LocalSlotKind.prices
        ? out.indexWhere((s) => s.kind == LocalSlotKind.prices && s.currency == need.currency)
        : -1;
    if (at < 0) {
      out.add(need);
      continue;
    }
    final first = out[at];
    out[at] = LocalSlot(
      kind: LocalSlotKind.prices,
      required: first.required || need.required,
      route: first.route,
      currency: first.currency,
      names: [...first.names, ...need.names],
    );
  }
  return out;
}

/// #1656 — at creation: what the chosen template will need locally,
/// because it never carries anyone's identity, bank or provider account.
class TemplateLocalNeedsView extends ConsumerWidget {
  const TemplateLocalNeedsView({super.key, required this.templateId});
  final String templateId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final needs =
        ref.watch(templateLocalNeedsProvider(templateId)).value ??
        const <LocalSlot>[];
    final shown = _pricesTogether([
      for (final s in needs)
        if (s.kind != LocalSlotKind.unknown) s,
    ]);
    if (shown.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('template-local-needs'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.localNeedsTitle,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        for (final s in shown)
          ListTile(
            // prices of two currencies stand beside each other
            key: ValueKey('template-local-need-${s.kind.name}${s.eventType ?? ''}${shown.firstWhere((o) => o.kind == s.kind).route == s.route ? '' : s.route}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.edit_note_outlined),
            title: Text(localSlotLabel(l10n, s)),
            subtitle: s.required
                ? null
                : Text(l10n.localSlotRecommended),
          ),
      ],
    );
  }
}

/// #1656 — in settings: what this space still lacks for the features it
/// has on, each with where to fill it in. Nothing when complete.
@visibleForTesting
class LocalReadinessCard extends ConsumerWidget {
  const LocalReadinessCard({super.key, required this.workspaceId});
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // #2865 — with invoicing on, the readiness card above already lists the
    // legal identity as a required section; it is not asked for twice.
    final readinessShown = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.memberGettingStarted);
    final identityAbove = readinessShown &&
        (ref.watch(workspaceReadinessProvider(workspaceId)).value ??
                const <ReadinessSection>[])
            .any((s) => s.area == ReadinessArea.legalIdentity);
    final gaps = [
      for (final s in ref.watch(workspaceLocalGapsProvider(workspaceId)).value ??
          const <LocalSlot>[])
        if (!(identityAbove && s.kind == LocalSlotKind.legalIdentity)) s,
    ];
    if (gaps.isEmpty) return const SizedBox.shrink();
    return Card(
      key: const ValueKey('local-readiness'),
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.localGapsTitle,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            for (final s in gaps)
              ListTile(
                key: ValueKey('local-gap-${s.kind.name}'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  s.required ? Icons.error_outline : Icons.info_outline,
                ),
                title: Text(localSlotLabel(l10n, s)),
                subtitle: s.required
                    ? null
                    : Text(l10n.localSlotRecommended),
                trailing: TextButton(
                  key: ValueKey('local-setup-open-${s.route}'),
                  onPressed: () => context.push(s.route),
                  child: Text(l10n.localSlotOpen),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// #1636 #1656 — the top of the space's settings: how far it is from a
/// first booking, then what its features still lack locally. #2869 — with
/// the setup guide on, its resume banner instead (ADR 0047 §6).
List<Widget> setupReadinessCards(String workspaceId) => [
  _SetupEntry(workspaceId: workspaceId),
];

class _SetupEntry extends ConsumerWidget {
  const _SetupEntry({required this.workspaceId});
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.setupGuide)
          ? SetupResumeBanner(workspaceId: workspaceId)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WorkspaceReadinessCard(workspaceId: workspaceId),
                LocalReadinessCard(workspaceId: workspaceId),
              ],
            );
}
