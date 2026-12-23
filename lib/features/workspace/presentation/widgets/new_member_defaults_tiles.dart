// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1294 — the "New members" rows of the workspace settings screen,
// written as their own file because that screen is at its length budget
// and because these rows are one setting's presentation and nothing
// else.
//
// Dumb, like `availability_tiles.dart`: a value in, a callback out.
// Every write goes through the screen's save path.
//
// The product default is shown beside the effective value when the
// workspace has configured nothing, because "nobody chose" and "chose
// the same as the default" look identical otherwise — and only one of
// them changes when the product default changes.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/new_member_defaults.dart';
import '../../domain/overage_policy.dart';

/// What happens to a new member once their entitlement is used up, in
/// the reader's words.
String newMemberOverageLabel(AppLocalizations l10n, OveragePolicy policy) =>
    switch (policy) {
      OveragePolicy.blocked => l10n.newMemberOverageBlocked,
      OveragePolicy.payg => l10n.newMemberOveragePayg,
      OveragePolicy.package => l10n.newMemberOveragePackage,
    };

class NewMemberDefaultsTiles extends StatelessWidget {
  const NewMemberDefaultsTiles({
    super.key,
    required this.defaults,
    required this.enabled,
    required this.onSubscriptionChanged,
    required this.onOveragePolicyChanged,
    this.failure,
    this.onRetry,
  });

  /// #1563 — null while the separate `billing_rules` read is in flight or
  /// has failed. The controls are not offered then, and the screen sends
  /// no `new_member_defaults` key at all: a form that renders before its
  /// value arrives must not save the fallback over what is configured.
  final NewMemberDefaults? defaults;

  /// What the read failed with, rather than not having answered (null).
  final Object? failure;
  final VoidCallback? onRetry;
  final bool enabled;
  final ValueChanged<int> onSubscriptionChanged;
  final ValueChanged<OveragePolicy> onOveragePolicyChanged;

  /// The section's heading, shown whatever state the read is in — the
  /// rows below it are what appears or does not.
  Widget _heading(ThemeData theme, AppLocalizations l10n) => SectionHeading(
        l10n.newMemberDefaultsTitle,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        style: theme.textTheme.titleMedium,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final defaults = this.defaults;
    if (defaults == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading(theme, l10n),
          if (failure case final error?)
            ReadFailureBanner(error: error, onRetry: onRetry ?? () {})
          else
            const SizedBox(height: KitMetrics.loadingSlotSmall, child: LoadingView()),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(theme, l10n),
        Text(
          defaults.configured
              ? (l10n.newMemberDefaultsConfigured)
              : defaults.subscriptionPct == 0
              ? l10n.newMemberDefaultsUnsetNoPlan
              : (l10n.newMemberDefaultsUnset),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(children: [
          Flexible(
            child: Text(l10n.newMemberSubscription),
          ),
          const Spacer(),
          IconButton(
            key: const ValueKey('new-member-pct-down'),
            tooltip: l10n.newMemberSubscriptionLess,
            icon: const Icon(Icons.remove),
            onPressed: enabled && defaults.subscriptionPct > 0
                ? () => onSubscriptionChanged(defaults.subscriptionPct - 5 < 0
                    ? 0
                    : defaults.subscriptionPct - 5)
                : null,
          ),
          Text(
            defaults.subscriptionPct == 0
                ? l10n.planNone
                : l10n.newMemberSubscriptionValue(
                    appFormatOf(context).ratePercent(defaults.subscriptionPct)),
            key: const ValueKey('new-member-pct'),
            style: theme.textTheme.titleMedium,
          ),
          IconButton(
            key: const ValueKey('new-member-pct-up'),
            tooltip: l10n.newMemberSubscriptionMore,
            icon: const Icon(Icons.add),
            onPressed: enabled && defaults.subscriptionPct < 100
                ? () => onSubscriptionChanged(
                    defaults.subscriptionPct + 5 > 100
                        ? 100
                        : defaults.subscriptionPct + 5)
                : null,
          ),
        ]),
        const SizedBox(height: AppSpacing.sm),
        RadioGroup<OveragePolicy>(
          key: const ValueKey('new-member-overage'),
          groupValue: defaults.overagePolicy,
          // RadioGroup wants a callback, not a nullable one, so the
          // disabled case is handled inside it rather than by passing
          // null — the tile stays dumb and the screen decides.
          onChanged: (value) {
            if (!enabled || value == null) return;
            onOveragePolicyChanged(value);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final policy in OveragePolicy.values)
                RadioListTile<OveragePolicy>(
                  key: ValueKey('new-member-overage-${policy.name}'),
                  dense: true,
                  // pay as you go comes on top of a plan
                  enabled: defaults.subscriptionPct > 0 ||
                      policy != OveragePolicy.payg,
                  value: policy,
                  title: Text(newMemberOverageLabel(l10n, policy)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
