// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/feature_lifecycle.dart';
import '../../domain/feature_switch_rows.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_process.dart';
import '../../providers/workspace_providers.dart';
import '../../providers/workspace_schema_providers.dart';
import '../feature_names.dart';
import '../feature_row_text.dart';
import '../start_features.dart';
import '../widgets/feature_capability_list.dart';
import '../widgets/feature_maturity_badge.dart';
import '../widgets/feature_missing_needs.dart';
import '../widgets/feature_switch_flow.dart';
import '../widgets/features_filter_bar.dart';
import '../widgets/features_table.dart';
import '../widgets/features_together_sheet.dart';
import '../widgets/features_view_switch.dart';
import '../widgets/process_overview.dart';

/// Owner-only feature management (#146). #1327 — it opens on the process
/// overview; one switch per registry feature is the second view, kept
/// whole for support (search, Changed, one flip). A toggle writes its
/// delta and refetches, so the gates apply immediately.
class FeaturesScreen extends ConsumerStatefulWidget {
  const FeaturesScreen({super.key, this.assessments = featureAssessments, this.asked});

  /// The query parameter that names the feature the page opens on.
  static const featureQuery = 'feature';

  /// The address of this page with [feature] found among the switches.
  static String locationOf(WorkspaceFeature feature) => Uri(
    path: Routes.features,
    queryParameters: {featureQuery: feature.name},
  ).toString();

  /// The feature named [name] in an address, or null for a name this version
  /// does not know.
  static WorkspaceFeature? featureNamed(String? name) =>
      WorkspaceFeature.values.asNameMap()[name];

  /// The feature somebody was sent here for: the page opens on the switches
  /// with its name in the search.
  final WorkspaceFeature? asked;

  /// #1850 — the maturity ledger; a test hands in its own.
  final Map<WorkspaceFeature, FeatureAssessment> assessments;

  @override
  ConsumerState<FeaturesScreen> createState() => _FeaturesScreenState();
}

class _FeaturesScreenState extends ConsumerState<FeaturesScreen> {
  final _search = TextEditingController();
  String _query = '';
  bool _changedOnly = false;
  /// Null until chosen: the desk opens on the table, a phone on the overview.
  bool? _switches;
  var _maturity = FeatureMaturityFilter.all;

  /// The feature the page was opened for, until it is shown: once, so that
  /// what the person searches for afterwards stays.
  late WorkspaceFeature? _toShow = widget.asked;

  /// A feature tapped on the overview, shown among the switches — the
  /// only place a flag is written until #1329's process activation.
  void _openFeature(String name) => setState(() => _showSwitch(name));

  /// Turns to the switches with [name] in the search.
  void _showSwitch(String name) {
    _switches = true;
    _changedOnly = false;
    _maturity = FeatureMaturityFilter.all;
    _search.text = name;
    _query = name;
  }

  /// Shows the feature the page was opened for, if it has not been shown.
  void _showAsked() {
    final asked = _toShow;
    if (asked == null) return;
    _toShow = null;
    _showSwitch(featureName(context.l10n, asked));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _showAsked();
  }

  @override
  void didUpdateWidget(FeaturesScreen old) {
    super.didUpdateWidget(old);
    if (old.asked == widget.asked) return;
    _toShow = widget.asked;
    _showAsked();
  }

  /// Keeps what is typed into the table's search for the list a narrower window shows, and for the table after it. The
  /// page is not built again for it: the table shows its own text. Whoever searches the switches has chosen them, so a
  /// narrow window does not go back to the overview.
  void _keepSearch(String text) {
    _switches = true;
    _query = text.trim();
    if (_search.text != text) _search.text = text;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    // The RAW stored set, not the effective one: a child's saved choice
    // must survive its parent being switched off (and its switch must
    // show that saved choice, greyed out).
    final raw = workspace == null
        ? const <WorkspaceFeature>{}
        : resolveEnabledFeatures(workspace.featureFlags);

    final schema = ref.watch(currentWorkspaceSchemaProvider);
    final withoutNeeds = needsLeftOut(workspace?.featureFlags ?? const {}, schema);

    // #1190 — one row per feature, already filtered, so the tier
    // headings and the empty state can both ask "did anything survive".
    // #4875 -- the features the processes count, no more.
    final hidden = notSelectableIn(workspace?.countryCode, raw, asked: widget.asked);
    final start = watchStartFeatures(ref, workspace);
    final (:rows, :changedCount) = featureSwitchRows(
      featureManifest.values.where((e) => !hidden.containsKey(e.feature)),
      changed: (entry) => featureChanged(entry, raw: raw, start: start),
      query: _query,
      changedOnly: _changedOnly,
      maturityMatches: (entry) => featureMaturityFilterMatches(
        _maturity,
        featureAssessmentOf(entry.feature, assessments: widget.assessments),
      ),
      textOf: (entry) => featureRowText(l10n, entry),
    );

    final desk =
        WindowClass.of(context).index >= WindowClass.expanded.index;
    final switches = _switches ?? desk;
    return Scaffold(
      appBar: pageBar(context,
        title: l10n.featuresTitle,
        actions: const [HelpDot('Features', anchor: HelpAnchor.featuresSwitch)],
      ),
      body: workspace == null
          ? const LoadingView()
          : Column(
              children: [
                FeaturesViewSwitch(
                  key: const ValueKey('features-features-view-switch'),
                  switches: switches,
                  onChanged: (value) => setState(() => _switches = value),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                    child: TextButton.icon(
                      key: const ValueKey('features-together'),
                      icon: const Icon(Icons.checklist_outlined),
                      label: Text(l10n.featuresTogetherTitle),
                      onPressed: () => showFeaturesTogether(
                        context,
                        workspace: workspace,
                        schema: ref.read(currentWorkspaceSchemaProvider),
                        assessments: widget.assessments,
                      ),
                    ),
                  ),
                ),
                FeatureMissingNeeds(workspace: workspace, scrolls: true),
                if (!switches)
                  Expanded(
                    child: ProcessOverview(
                      raw: raw,
                      withoutNeeds: withoutNeeds,
                      country: workspace.countryCode,
                      onOpenFeature: (f) => _openFeature(featureName(l10n, f)),
                    ),
                  )
                // #3619 — at the desk the switches are a records table.
                else if (desk)
                  Expanded(
                    // The table takes its search when it is made: another
                    // feature asked for makes it again.
                    child: KeyedSubtree(
                      key: ValueKey('features-table-of-${widget.asked?.name}'),
                      child: FeaturesTable(
                        key: const ValueKey('features-table'),
                        raw: raw,
                        withoutNeeds: withoutNeeds,
                        start: start,
                        assessments: widget.assessments,
                        query: _search.text,
                        onQuery: _keepSearch,
                        asked: widget.asked,
                        country: workspace.countryCode,
                        schema: schema,
                        onChanged: (feature, {required value}) =>
                            switchWorkspaceFeature(context, ref,
                                workspace: workspace,
                                feature: feature, value: value,
                                assessments: widget.assessments),
                      ),
                    ),
                  )
                else ...[
                  FeaturesFilterLine(
                    controller: _search,
                    onQuery: (value) => setState(() => _query = value.trim()),
                    changedOnly: _changedOnly,
                    onChangedOnly: (value) =>
                        setState(() => _changedOnly = value),
                    changedCount: changedCount,
                    maturity: _maturity,
                    onMaturity: (value) => setState(() => _maturity = value),
                  ),
                  Expanded(
                    child: FeatureCapabilityList(
                      key: const ValueKey('features-feature-capability-list'),
                      rows: rows,
                      raw: raw,
                      withoutNeeds: withoutNeeds,
                      country: workspace.countryCode,
                      schema: schema,
                      assessments: widget.assessments,
                      // the best answer to a typed word comes first, wherever it shows up
                      surfaceHeadings: _query.isEmpty,
                      // Hidden while filtering: somebody who typed a name
                      // is past being introduced. The list takes the
                      // answer, not the filter state — "is the owner
                      // filtering" is a question about these controls.
                      showHint: _query.isEmpty &&
                          !_changedOnly &&
                          _maturity == FeatureMaturityFilter.all,
                      onChanged: (feature, {required value}) => switchWorkspaceFeature(
                        context,
                        ref,
                        workspace: workspace,
                        feature: feature,
                        value: value,
                        assessments: widget.assessments,
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
