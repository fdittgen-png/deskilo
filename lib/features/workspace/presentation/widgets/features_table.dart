// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3619 (desk M6) — the features at the desk: one records table (#3606) of
// every feature, what it does, whether it is on and what it depends on, with
// the table's filter and On, Off and Changed as chips. A switch is the same
// write as on the list (switchWorkspaceFeature): a child brings its parent,
// a feature the country does not offer is never switched on.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/mouse_presence.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/feature_lifecycle.dart';
import '../../domain/feature_switch_rows.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_process.dart';
import '../feature_copy.dart';
import '../feature_names.dart';
import '../feature_row_text.dart';
import '../feature_when_off_copy.dart';
import 'feature_maturity_badge.dart';

/// The features as a table; [onChanged] writes a switch.
class FeaturesTable extends StatelessWidget {
  const FeaturesTable({
    super.key,
    required this.raw,
    this.withoutNeeds = const {},
    required this.country,
    required this.onChanged,
    this.start,
    this.schema,
    this.query = '',
    this.assessments = featureAssessments,
    this.asked,
    this.onQuery,
  });

  /// What the mark beside each name reads: a switch no longer asks about beta, the mark says it.
  final Map<WorkspaceFeature, FeatureAssessment> assessments;

  /// #4876 -- the search the table opens on: a feature's card names it.
  final String query;

  /// The feature the page was opened for: listed even when the country does
  /// not offer it, so that its row says why.
  final WorkspaceFeature? asked;

  /// Told what is typed into the table's search.
  final ValueChanged<String>? onQuery;

  /// The stored set (a child's saved choice survives its parent's off).
  final Set<WorkspaceFeature> raw;

  /// The functions whose needs are not asked in this business (`needsLeftOut`).
  final Set<WorkspaceFeature> withoutNeeds;

  /// What the business started with: "Changed" is what differs from it. Null while its kind is not known: what every new
  /// business starts with.
  final Set<WorkspaceFeature>? start;
  final String country;

  /// #3729 — the schema of the installation hosting the workspace (null: not
  /// established); a feature it is too old for is never switched on.
  final int? schema;
  final void Function(WorkspaceFeature feature, {required bool value})
  onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final effective = effectiveFeatures(raw, withoutNeeds: withoutNeeds);
    return RecordsTable<FeatureManifestEntry>(
      tableId: 'features',
      // #4875 -- the features the processes count, no more.
      rows: [
        for (final e in featureManifest.values)
          if (!notSelectableIn(country, raw, asked: asked).containsKey(e.feature)) e,
      ],
      keyOf: (e) => e.feature.name,
      searchText: (e) => featureName(l, e.feature),
      rankOf: (e, typed) => featureRowRank(typed, featureRowText(l, e)),
      onOpen: (_) {},
      empty: Center(child: Text(l.featuresTitle)),
      initialQuery: RecordsQuery(sortColumn: 'feature', text: query),
      onFiltered: onQuery,
      chips: [
        RecordChip(
          id: 'on',
          label: l.processFeatureOn,
          keeps: (e) => effective.contains(e.feature),
        ),
        RecordChip(
          id: 'off',
          label: l.processFeatureOff,
          keeps: (e) => !effective.contains(e.feature),
        ),
        RecordChip(
          id: 'changed',
          label: l.featuresFilterChanged,
          keeps: (e) => featureChanged(e, raw: raw, start: start ?? generalStartFeatures),
        ),
      ],
      columns: [
        RecordColumn(
          id: 'feature',
          label: l.featuresColFeature,
          flex: 3,
          hideable: false,
          sortKey: (e) => featureName(l, e.feature).toLowerCase(),
          cell: (_, e) => Wrap(
            spacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(featureName(l, e.feature)),
              FeatureMaturityBadge(assessment: featureAssessmentOf(e.feature, assessments: assessments)),
            ],
          ),
        ),
        RecordColumn(
          id: 'does',
          label: l.featuresColDoes,
          flex: 6,
          cell: (_, e) => _WhatItDoes(feature: e.feature, effective: effective),
        ),
        RecordColumn(
          id: 'state',
          label: l.featuresColState,
          flex: 2,
          sortKey: (e) => raw.contains(e.feature) ? 0 : 1,
          cell: (_, e) => _FeatureSwitch(
            name: featureName(l, e.feature),
            on: raw.contains(e.feature),
            action: _action(l, e),
            row: e,
          ),
        ),
        RecordColumn(
          id: 'depends',
          label: l.featuresColDepends,
          flex: 3,
          cell: (_, e) => Text(featureStandsOnNames(l, e)),
        ),
      ],
      nameOf: (e) => featureName(l, e.feature),
      // The switch is the row's action too: the table's keyboard reaches it.
      rowActions: (e) => [_action(l, e)],
      cardBuilder: (context, e) => ListTile(
        key: ValueKey('features-card-${e.feature.name}'),
        title: Text(featureName(l, e.feature)),
        subtitle: _WhatItDoes(feature: e.feature, effective: effective),
        trailing: Text(
          raw.contains(e.feature) ? l.processFeatureOn : l.processFeatureOff,
        ),
      ),
    );
  }

  /// Switch on or off; a feature the country does not offer is never
  /// switched on (a stored on can be switched off).
  RecordAction<FeatureManifestEntry> _action(
    AppLocalizations l,
    FeatureManifestEntry e,
  ) {
    final on = raw.contains(e.feature);
    final schemaNote = featureSchemaNote(l, e.feature, schema);
    final available =
        featureAvailableIn(e.availableIn, country) && schemaNote == null;
    return RecordAction(
      id: 'switch',
      label: on ? l.processSwitchOff : l.processSwitchOn,
      icon: on ? Icons.toggle_on_outlined : Icons.toggle_off_outlined,
      inRow: false,
      unavailable: available || on
          ? null
          : schemaNote ?? featureAvailableNote(l, e.availableIn!),
      onRun: (e) => onChanged(e.feature, value: !on),
    );
  }
}

/// What [feature] does, and under it what keeps applying while it is off.
class _WhatItDoes extends StatelessWidget {
  const _WhatItDoes({required this.feature, required this.effective});

  final WorkspaceFeature feature;

  /// What is on, a switch whose parent is off left out.
  final Set<WorkspaceFeature> effective;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final does = Text(featureDescription(l10n, feature));
    final kept = featureKeptWhileOff(l10n, feature, effective);
    if (kept == null) return does;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        does,
        Text(
          kept,
          key: ValueKey('features-table-kept-${feature.name}'),
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// The switch of one feature in its row, named after the feature. It runs the
/// row's own [action], so it keeps that action's guard and its question, and
/// says on touch or hover why it cannot be switched.
class _FeatureSwitch extends StatelessWidget {
  const _FeatureSwitch({
    required this.name,
    required this.on,
    required this.action,
    required this.row,
  });

  final String name;
  final bool on;
  final RecordAction<FeatureManifestEntry> action;
  final FeatureManifestEntry row;

  @override
  Widget build(BuildContext context) {
    final reason = action.unavailable;
    final control = MergeSemantics(
      child: Semantics(
        label: name,
        child: Switch(
          key: ValueKey('features-table-switch-${row.feature.name}'),
          value: on,
          // A mouse's rows are short; a finger keeps the full target.
          materialTapTargetSize: MousePresence.connected
              ? MaterialTapTargetSize.shrinkWrap
              : MaterialTapTargetSize.padded,
          onChanged: reason == null ? (_) => action.onRun(row) : null,
        ),
      ),
    );
    return reason == null ? control : Tooltip(message: reason, child: control);
  }
}
