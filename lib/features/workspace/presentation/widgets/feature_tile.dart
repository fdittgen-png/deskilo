// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../domain/feature_lifecycle.dart';
import '../../domain/feature_operation.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/workspace_schema_providers.dart';
import '../feature_help.dart';
import '../feature_surface_labels.dart';
import 'feature_maturity_badge.dart';

/// #1221 — the heading of one part of the app: what it is called, what
/// that part of the app is for, and what it looks like on the bar.
///
/// It replaced a tier heading, which sorted the list by a judgement
/// ("core" / "platform") rather than by a place. An owner looking for
/// the VAT one thinks "Money", never "platform tier".
class FeatureSurfaceHeading extends StatelessWidget {
  const FeatureSurfaceHeading({super.key, required this.surface});

  final FeatureSurface surface;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      key: ValueKey('feature-surface-${surface.name}'),
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.xl, AppSpacing.lg, AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            featureSurfaceIcon(surface),
            size: 20,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  featureSurfaceName(context, l10n, surface).toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    letterSpacing: 1.1,
                  ),
                ),
                Text(
                  featureSurfaceHint(l10n, surface),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One feature row: children indent under their parent, carry the
/// "Requires X" note, and grey out while the parent (chain) is off.
class FeatureTile extends ConsumerWidget {
  const FeatureTile({
    super.key,
    required this.entry,
    required this.name,
    required this.description,
    required this.requiresLabel,
    required this.value,
    required this.inactive,
    required this.alsoEnables,
    required this.onChanged,
    this.assessment,
    this.keptWhileOff,
    this.unavailableNote,
    this.roomyTargets = false,
  });

  final FeatureManifestEntry entry;
  final String name;
  final String description;
  final String? requiresLabel;
  final bool value;

  /// On, but held back by a parent that is off — the switch still reads
  /// the owner's choice, and the subtitle says why nothing happens.
  final bool inactive;

  /// What turning this on would switch on as well, already named.
  final List<String> alsoEnables;
  /// Null when the switch cannot be turned on here (#3300: a feature its
  /// country does not offer); a stored ON can still be turned off.
  final ValueChanged<bool>? onChanged;

  /// #1850 — the row's maturity and lifecycle; the registry's when null.
  final FeatureAssessment? assessment;

  /// What keeps applying while the switch is off; null when it is on, and when nothing does.
  final String? keptWhileOff;

  /// #2454 — why the feature is unavailable in the workspace's country
  /// ("Available in the European Union"); null when it is available. The
  /// owner's switch is kept and shown, but nothing happens.
  final String? unavailableNote;

  /// A page that is walked at the desk (the Stock settings) gives the More /
  /// Less control the full 48 dp target; the Features screen keeps it inline.
  final bool roomyTargets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final child = entry.requires != null;
    // #1851 C — only a server that runs the classes may be described as
    // keeping open work answerable; an older, offline or unknown one is
    // not claimed to.
    final keepsWork = featureKeepsExistingWork(entry.feature);
    final confirmed = keepsWork &&
        serverKeepsExistingWork(
          entry.feature,
          ref.watch(currentWorkspaceSchemaProvider),
        );
    final notes = [
      ?requiresLabel,
      if (!value && alsoEnables.isNotEmpty)
        l10n.featureAlsoEnables(alsoEnables.join(', ')),
      // #1851 — what off means for a feature whose open work survives it.
      if (!value && confirmed)
        l10n.featureIntakeStoppedNote,
      if (!value && keepsWork && !confirmed)
        l10n.featureIntakeUnconfirmedNote,
      if (value && inactive)
        l10n.featureHeldBack,
      ?unavailableNote,
    ];
    // #1221 — the lead sentence says WHAT it is; the rest says how it
    // behaves, and only matters for the one row you stopped on. The
    // descriptions average 158 characters and run to 390, so shown
    // whole they were prose you scrolled past rather than read.
    final split = splitFeatureDescription(description);
    final held = (value && inactive) || unavailableNote != null;
    return Padding(
      padding: child ? const EdgeInsets.only(left: AppSpacing.xl) : EdgeInsets.zero,
      child: SwitchListTile(
        key: ValueKey('feature-${entry.feature.name}'),
        // #1190 — 102 of these at roughly 230 px each was thirteen
        // screens of scrolling. Compact takes the padding, never the
        // text: the description is the half that earns its room.
        visualDensity: VisualDensity.compact,
        isThreeLine: notes.isNotEmpty,
        // #4608 -- a Wrap, not a Row: a long name in another language at large text puts the help dot and the tier
        // on the next line instead of past the edge
        title: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(name),
            // #4350 — a feature whose pages an owner must be able to find carries the guide section
            // that says what switching it on adds.
            if (featureHelpAnchors[entry.feature] case final anchor?) HelpDot(name, anchor: anchor),
            // The tier the grouping used to be: a space that wants only
            // the basics can still see at a glance which rows are the
            // deliberate extras.
            if (entry.tier == FeatureTier.platform) ...[
              const SizedBox(width: AppSpacing.xs),
              _TierChip(tier: entry.tier),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // #1850 — its own line: beside the title it squeezed the
            // name at phone width and at large text.
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
              child: FeatureMaturityBadge(
                assessment: assessment ?? featureAssessmentOf(entry.feature),
              ),
            ),
            Text(
              split.lead,
              style: held ? TextStyle(color: theme.colorScheme.error) : null,
            ),
            if (split.rest.isNotEmpty)
              _MoreAbout(
                key: ValueKey('feature-more-${entry.feature.name}'),
                text: split.rest,
                roomy: roomyTargets,
              ),
            if (keptWhileOff case final kept?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxs),
                child: Text(
                  kept,
                  key: ValueKey('feature-kept-${entry.feature.name}'),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            for (final note in notes)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxs),
                child: Text(
                  note,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: held
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        value: value,
        onChanged: onChanged,
      ),
    );
  }
}

/// The detail behind a feature's lead sentence, folded away (#1221).
class _MoreAbout extends StatefulWidget {
  const _MoreAbout({super.key, required this.text, required this.roomy});

  final String text;

  /// The More / Less control gets the full 48 dp target.
  final bool roomy;

  @override
  State<_MoreAbout> createState() => _MoreAboutState();
}

class _MoreAboutState extends State<_MoreAbout> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_open)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xxs),
            child: Text(
              widget.text,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        // A plain inline control, not an IconButton: it sits inside a
        // switch row, and a 48 dp target here would fight the switch
        // for the row's height and for the tap.
        InkWell(
          key: const ValueKey('feature-tile-less'),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: widget.roomy
                ? const EdgeInsets.symmetric(vertical: AppSpacing.lg, horizontal: AppSpacing.md)
                : const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
            child: Text(
              _open
                  ? (l10n.featureLess)
                  : (l10n.featureMore),
              style: theme.textTheme.labelMedium
                  ?.copyWith(color: theme.colorScheme.primary),
            ),
          ),
        ),
      ],
    );
  }
}

/// #1221 — what the tier heading became: a mark on the rows that are
/// deliberate extras rather than the sorting key of the whole screen.
class _TierChip extends StatelessWidget {
  const _TierChip({required this.tier});

  final FeatureTier tier;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: KitMetrics.chipInset, vertical: KitMetrics.hairline),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: AppRadius.smAll,
      ),
      child: Text(
        l10n.featureTierPlatform,
        style: theme.textTheme.labelSmall
            ?.copyWith(color: theme.colorScheme.onSecondaryContainer),
      ),
    );
  }
}
