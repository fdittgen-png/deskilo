// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/help/help_hint.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/feature_lifecycle.dart';
import '../../domain/workspace_feature.dart';
import '../feature_copy.dart';
import '../feature_names.dart';
import '../feature_row_text.dart';
import '../feature_when_off_copy.dart';
import 'feature_tile.dart';

/// The capability list of the Features screen: the surface headings and
/// one [FeatureTile] per row, or the empty state when a filter matched
/// nothing.
///
/// Extracted from `features_screen.dart` for #1327. The screen owns the
/// *filtering* — which rows survive the search and the changed-only
/// switch — and this widget owns the *rendering* of whatever survived.
/// That split is what lets the process-first overview (#1327's real
/// subject) grow a second presentation over the same rows without
/// touching the screen's state, and it took the screen back under its
/// length budget on the way.
///
/// It deliberately takes no filter state. [showHint] arrives already
/// decided, because "is the owner filtering" is a question about the
/// screen's controls, not about this list.
class FeatureCapabilityList extends StatelessWidget {
  const FeatureCapabilityList({
    super.key,
    required this.rows,
    required this.raw,
    this.withoutNeeds = const {},
    required this.showHint,
    required this.onChanged,
    this.assessments = featureAssessments,
    this.country,
    this.schema,
    this.shrinkWrap = false,
    this.roomyTargets = false,
    this.surfaceHeadings = true,
  });

  /// The rows that survived the screen's filter, in the order they were found.
  final List<FeatureManifestEntry> rows;

  /// The RAW stored set, not the effective one: a child's saved choice
  /// must survive its parent being switched off, and its switch must
  /// show that saved choice, greyed out.
  final Set<WorkspaceFeature> raw;

  /// The functions whose needs are not asked in this business (`needsLeftOut`).
  final Set<WorkspaceFeature> withoutNeeds;

  /// Whether to show the contextual how-to above the list. False while
  /// filtering: somebody who typed a name is past being introduced.
  final bool showHint;

  final void Function(WorkspaceFeature feature, {required bool value}) onChanged;

  /// #1850 — the maturity ledger the badges read.
  final Map<WorkspaceFeature, FeatureAssessment> assessments;

  /// #2454 — the workspace's country; a feature not available in it says why.
  final String? country;

  /// #3729 — the schema the installation hosting the workspace runs; a feature
  /// it is too old for says why and is never offered for activation. Null:
  /// not established, nothing is withheld.
  final int? schema;

  /// Sized to its rows, inside a page that scrolls itself (the Stock settings).
  final bool shrinkWrap;

  /// The rows' More / Less controls get the full 48 dp target.
  final bool roomyTargets;

  /// #5061 -- the heading of each surface over its rows. Off on a page whose own section names the features (the Stock
  /// settings): the stock's features sit on the Money surface, and its heading there read as the page's own.
  /// Without headings the rows stand as given: a search puts those found by their name first.
  final bool surfaceHeadings;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    if (rows.isEmpty) {
      return EmptyState(
        key: const ValueKey('features-no-match'),
        icon: Icons.search_off_outlined,
        title: l10n.featuresNoMatch,
      );
    }

    return ListView(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      children: [
        // #606 — contextual how-to; gated inside the widget.
        if (showHint) const HelpHint(HelpHintId.features),
        // #1063 — two sections, so that reaching for a platform
        // capability is a deliberate act rather than the state the
        // workspace woke up in. Registry order is kept INSIDE each
        // tier: the hierarchy indents children under their parent, and
        // a parent and its child are always in the same tier.
        // #1221 — grouped by WHERE it shows up. The tier answers
        // "should a space like mine have this"; the surface answers
        // "where would I see it", which is the question an owner
        // actually arrives with. The tier survives as a chip on the row.
        if (surfaceHeadings)
          for (final surface in FeatureSurface.values) ...[
            // A heading over nothing is worse than no heading: while
            // filtering, a surface that matched nothing is simply absent.
            if (rows.any((e) => e.surface == surface)) FeatureSurfaceHeading(surface: surface),
            for (final entry in rows)
              if (entry.surface == surface) _tile(l10n, entry),
          ]
        else
          for (final entry in rows) _tile(l10n, entry),
      ],
    );
  }

  Widget _tile(AppLocalizations l10n, FeatureManifestEntry entry) {
    final missing = alsoEnabledWith(raw: raw, feature: entry.feature, withoutNeeds: withoutNeeds);
    final standsOn = featureStandsOnNames(l10n, entry);
    final schemaNote = featureSchemaNote(l10n, entry.feature, schema);
    final available =
        featureAvailableIn(entry.availableIn, country) && schemaNote == null;
    return FeatureTile(
      key: ValueKey('feature-tile-${entry.feature.name}'),
      roomyTargets: roomyTargets,
      entry: entry,
      assessment:
          featureAssessmentOf(entry.feature, assessments: assessments),
      name: featureName(l10n, entry.feature),
      description: featureDescription(l10n, entry.feature),
      keptWhileOff: featureKeptWhileOff(l10n, entry.feature, effectiveFeatures(raw, withoutNeeds: withoutNeeds)),
      requiresLabel: standsOn.isEmpty ? null : l10n.featureRequires(standsOn),
      value: raw.contains(entry.feature),
      // #800 — every switch is live. A child no longer waits for its
      // parent: turning it on brings the parent with it, which is what
      // an owner means by "switch this on".
      inactive: missing.isNotEmpty,
      alsoEnables: [for (final f in missing) featureName(l10n, f)],
      // #3300 — a feature the space's country does not offer is never
      // offered for activation; a stored ON keeps its value and can be
      // turned off.
      onChanged: available || raw.contains(entry.feature)
          ? (value) => onChanged(entry.feature, value: value)
          : null,
      unavailableNote: schemaNote ??
          (available ? null : featureAvailableNote(l10n, entry.availableIn!)),
    );
  }
}
