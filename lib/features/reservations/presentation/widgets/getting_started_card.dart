// SPDX-License-Identifier: AGPL-3.0-or-later
// #1654: render the hub's facts and one optional action; never submit a task.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/route_access.dart' show mayOpen;
import '../../../../core/demo/presentation/demo_environment.dart' show DemoEnvironment;
import '../../../../core/help/guide_site.dart';
import '../../../../core/help/help_arbiter.dart';
import '../../../../core/help/help_hint.dart';
import '../../../../core/help/help_hint_providers.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/domain/money_face.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/presentation/widgets/setup_resume_banner.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/getting_started_hint.dart';
import '../getting_started_copy.dart';

/// #4844 -- where "View my membership" leads: the month's statement, which
/// states the plan and the allowance used and left, when the person may open
/// Money; else the membership section of their settings, shown first.
String membershipViewRoute({required bool moneyOpens}) => moneyOpens
    ? '${Routes.money}?face=${MoneyFace.statement.name}'
    : '${Routes.settings}?section=membership';

/// Restore only the dismissal for the immutable scope rendered by the hub.
VoidCallback? gettingStartedReopen(WidgetRef ref, String? key) {
  final dismissed = ref.watch(dismissedHelpHintsProvider).value;
  if (key == null || dismissed == null || !dismissed.contains(key)) return null;
  return () => ref.read(dismissedHelpHintsProvider.notifier).restore(key);
}

/// The hint the Get started card would show now, or null when it shows
/// nothing (flag off, dismissed, still loading, or no card for these
/// facts). The card and [ReserveHelpHost] ask the same question.
GettingStartedHint? _visibleGettingStartedHint(
  WidgetRef ref, {
  required GettingStartedFacts facts,
  required String? seenKey,
  String? workspaceId,
}) {
  final dismissed = ref.watch(dismissedHelpHintsProvider).value;
  if (dismissed == null) return null;
  final standing = facts.membership.known ? facts.membership.value : null;
  // Only someone who may configure the space asks; a refusal reads as
  // no answer, and no answer guides nobody.
  final readiness = workspaceId != null &&
          (standing == MembershipStanding.owner ||
              standing == MembershipStanding.administrator)
      ? watchWorkspaceReadiness(ref, workspaceId)
      : null;
  final hint = chooseGettingStartedHint(facts,
      dismissed: seenKey == null || dismissed.contains(seenKey),
      ownerGuidance: readinessGuidance(readiness));
  return hint != null && hint.showsCard ? hint : null;
}

/// #1853 A — the Reserve hub's ONE help slot. The Get started card names
/// the current next step, so it outranks the generic tip carousel; the
/// carousel takes the slot only when there is no next step to show.
/// Each keeps its own flag and its own dismissal key — nothing is merged
/// or re-enabled — and the two never render together.
class ReserveHelpHost extends ConsumerWidget {
  const ReserveHelpHost({
    required this.facts,
    required this.seenKey,
    required this.onChooseTime,
    this.workspaceId,
    super.key,
  });

  final GettingStartedFacts facts;
  final String? seenKey;
  final VoidCallback onChooseTime;
  final String? workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // #2869 (ADR 0047 §6) — for whoever configures the space, the setup
    // guide's banner takes the slot while a milestone is still open.
    final standing = facts.membership.known ? facts.membership.value : null;
    if (setupResumeBannerFor(
          ref,
          workspaceId,
          compact: true,
          configures: standing == MembershipStanding.owner ||
              standing == MembershipStanding.administrator,
        )
        case final banner?) {
      return banner;
    }
    final next = _visibleGettingStartedHint(ref,
        facts: facts, seenKey: seenKey, workspaceId: workspaceId);
    if (next == null) return const HelpHint(HelpHintId.reserve);
    return GettingStartedCard(
      facts: facts,
      seenKey: seenKey,
      onChooseTime: onChooseTime,
      workspaceId: workspaceId,
    );
  }
}

class GettingStartedCard extends ConsumerWidget {
  const GettingStartedCard({
    required this.facts,
    required this.seenKey,
    required this.onChooseTime,
    this.workspaceId,
    super.key,
  });

  /// #1636 — whose readiness an owner or administrator is guided by.
  final String? workspaceId;

  final GettingStartedFacts facts;
  final String? seenKey;

  /// The hub's own date picker — the existing way to choose a time.
  final VoidCallback onChooseTime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seenKey = this.seenKey;
    final hint = _visibleGettingStartedHint(ref,
        facts: facts, seenKey: seenKey, workspaceId: workspaceId);
    if (hint == null) return const SizedBox.shrink();
    // #1867 — a guide step or a blocker outranks the next-step advice.
    if (ref.watch(helpSlotProvider) != HelpSlot.tips) {
      return const SizedBox.shrink();
    }

    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final title =
        l10n.gettingStartedTitle(facts.workspaceName);
    final lines = <String>[
      if (hint.standing != null) GettingStartedCopy.standing(l10n, hint.standing!),
      GettingStartedCopy.reason(l10n, hint),
      if (hint.allowance != null)
        l10n.gettingStartedAllowance(hint.allowance!),
    ];
    final (String actionLabel, VoidCallback onAction) = switch (hint.action!) {
      GettingStartedAction.chooseTime => (
        hint.reason == GettingStartedReason.closedToday
            ? (l10n.gettingStartedActionChooseDay)
            : (l10n.gettingStartedActionChooseTime),
        onChooseTime,
      ),
      GettingStartedAction.viewMembership => (
        l10n.gettingStartedActionMembership,
        () {
          final moneyOpens = ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.moneyTab) &&
              mayOpen(Routes.money, ref.read(myPermissionsProvider));
          final route = membershipViewRoute(moneyOpens: moneyOpens);
          // Money is a tab of its own; Settings opens over the hub, as before.
          moneyOpens ? context.go(route) : context.push(route);
        },
      ),
      GettingStartedAction.finishSetup => (
        l10n.gettingStartedActionFinishSetup,
        () => context.push(hint.setupStep?.route ?? '/workspace-settings'),
      ),
      GettingStartedAction.openHelp => (
        l10n.gettingStartedActionHelp,
        () => openGuide(ref, context, anchor: 'user.start.get-started'),
      ),
    };

    return Semantics(
      container: true,
      label:
          l10n.gettingStartedSemantics,
      child: Card(
        key: const ValueKey('getting-started-card'),
        margin: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        color: scheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.flag_outlined,
                    size: 20,
                    color: scheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        title,
                        key: const ValueKey('getting-started-title'),
                        style: textTheme.titleSmall?.copyWith(
                          color: scheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              ?_environment(context, production: facts.production),
              const SizedBox(height: AppSpacing.xs),
              Text(
                lines.join(' '),
                key: const ValueKey('getting-started-text'),
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSecondaryContainer,
                ),
              ),
              if (hint.booking != null)
                Text(
                  GettingStartedCopy.booking(l10n, hint.booking!),
                  key: const ValueKey('getting-started-booking'),
                  style: textTheme.bodySmall?.emphasised.copyWith(
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              // A Wrap, not a Row: at 360 dp with large text the two
              // buttons stack rather than overflow, and each keeps its
              // 48 dp target.
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.xs,
                children: [
                  _dismissButton(ref, seenKey, scheme, l10n),
                  FilledButton.tonal(
                    key: const ValueKey('getting-started-primary'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(
                        kMinInteractiveDimension,
                        kMinInteractiveDimension,
                      ),
                    ),
                    onPressed: onAction,
                    child: Text(actionLabel),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }


  /// "Not now": on the card's own colour, not the primary, which reads at
  /// about 2:1 on it in the dark theme (#4022).
  Widget _dismissButton(
    WidgetRef ref,
    String? seenKey,
    ColorScheme scheme,
    AppLocalizations l10n,
  ) => TextButton(
    key: const ValueKey('getting-started-dismiss'),
    style: TextButton.styleFrom(
      foregroundColor: scheme.onSecondaryContainer,
      minimumSize: const Size(
        kMinInteractiveDimension,
        kMinInteractiveDimension,
      ),
    ),
    onPressed: seenKey == null
        ? null
        : () => ref.read(dismissedHelpHintsProvider.notifier).dismiss(seenKey),
    child: Text(l10n.gettingStartedNotNow),
  );
}

/// Which environment the space is, under its title; #3282 — the Demo is
/// neither, and names none.
Widget? _environment(BuildContext context, {required bool production}) {
  if (DemoEnvironment.maybeOf(context) != null) return null;
  final l10n = context.l10n;
  return Text(
    production ? l10n.gettingStartedEnvProd : l10n.gettingStartedEnvDev,
    key: const ValueKey('getting-started-environment'),
    style: Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSecondaryContainer,
    ),
  );
}
