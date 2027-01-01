// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/apply_template.dart';
import '../../application/local_needs.dart';
import '../../domain/template_preview.dart';
import '../../domain/template_process_view.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_template.dart';
import '../../providers/workspace_providers.dart';
import '../configuration_words.dart';
import '../feature_names.dart';
import '../process_names.dart';
import '../template_words.dart';
import 'configuration_left_list.dart';
import 'configuration_refusals_dialog.dart';
import 'local_setup_views.dart';
import 'template_group_label.dart';

/// #1280 S2 — flow B: apply a template to a workspace that already runs.
///
/// "Apply template" in a configured workspace was one button that merged
/// everything the template carries. Now the sheet shows what the SERVER
/// says would change, one row per group:
///
///   * **New** is ticked;
///   * **Changes what you have** is offered but unticked, so the existing
///     configuration is kept unless somebody chooses otherwise;
///   * **Already the same** has nothing to apply;
///   * **Needs attention** is shown with the server's reason, never
///     selectable — and so is a group this build cannot name.
///
/// The button names the count, "Apply N changes", and prices or roles ask
/// once more, naming the groups, before anything is written.
///
/// Returns the number of changes applied, or null when nothing was.
Future<int?> showTemplateApplySheet(BuildContext context, WidgetRef ref,
    String workspaceId, WorkspaceTemplate template) {
  return showAppSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (_) =>
        TemplateApplySheet(workspaceId: workspaceId, template: template),
  );
}

@visibleForTesting
class TemplateApplySheet extends ConsumerStatefulWidget {
  const TemplateApplySheet({
    super.key,
    required this.workspaceId,
    required this.template,
  });

  final String workspaceId;
  final WorkspaceTemplate template;

  @override
  ConsumerState<TemplateApplySheet> createState() => _TemplateApplySheetState();
}

class _TemplateApplySheetState extends ConsumerState<TemplateApplySheet> {
  late Future<TemplatePreview> _preview = _readPreview();

  Future<TemplatePreview> _readPreview() =>
      previewTemplate(ref, widget.workspaceId, widget.template);
  Set<String>? _selected;
  bool _busy = false;
  // #1658 — one request per review: a retry after a lost answer replays it.
  final _requestId = newRequestId();

  static String stateLabel(AppLocalizations l10n, TemplateGroupState state) =>
      switch (state) {
        TemplateGroupState.isNew => l10n.libraryStateNew,
        TemplateGroupState.change =>
          l10n.libraryStateChange,
        TemplateGroupState.matching =>
          l10n.libraryStateMatching,
        TemplateGroupState.needsAttention ||
        TemplateGroupState.unknown =>
          l10n.libraryStateAttention,
      };

  static String? reasonText(AppLocalizations l10n, String? reason) =>
      switch (reason) {
        null => null,
        _feeScheduleReplaced => l10n.libraryReasonFeeSchedule,
        final other => other,
      };

  Future<void> _apply(AppLocalizations l10n, TemplatePreview preview) async {
    final selected = _selected ?? const <String>{};
    final sensitive = [
      for (final g in preview.groups)
        if (selected.contains(g.wire) && g.group.needsConfirmation)
          templateGroupLabel(l10n, g.group),
    ];
    if (sensitive.isNotEmpty) {
      final ok = await showAppDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(l10n.libraryConfirmSensitive(sensitive.join(', '))),
          actions: [
            TextButton(
                key: const ValueKey('template-apply-sheet-text-button'),
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel)),
            FilledButton(
                key: const ValueKey('library-apply-sensitive-confirm'),
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(MaterialLocalizations.of(ctx).okButtonLabel)),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final count = preview.changesFor(selected);
    setState(() => _busy = true);
    var result = const TemplateApplyResult();
    final done = await runGuarded(
      context,
      domain: 'workspace',
      message: 'apply template failed',
      errorText: l10n.libraryApplyFailed,
      requestId: _requestId,
      action: () async => result = await applyTemplateGroups(
          ref, widget.workspaceId, widget.template, selected,
          requestId: _requestId),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!done) return;
    // #1658 — a template republished since the preview, or a request id
    // reused, applied nothing: say so and close, so a fresh review opens.
    if (!result.status.tookEffect) {
      AppSnack.error(
        context,
        result.status == TemplateApplyStatus.stale
            ? (context.l10n.templateChangedSinceReview)
            : (context.l10n.templateApplyConflict),
      );
      ref.invalidate(workspaceTemplatesProvider);
      Navigator.of(context).pop();
      return;
    }
    // #1656 — prices in another currency are never relabelled; say so.
    final words = context.l10n;
    final notes = [
      if (result.prices == TemplatePriceOutcome.currencyMismatch)
        words.templatePricesOtherCurrency,
      // #1657 — a policy restricted to named validators is never opened
      // to everyone: it waits for the owner's own choice.
      if (result.validationBlocked.isNotEmpty)
        words.templateValidatorsToChoose(result.validationBlocked
                .map((t) => eventTypeWord(words, t))
                .join(', ')),
    ];
    if (notes.isNotEmpty) AppSnack.info(context, notes.join('\n'));
    final left = await stillToDo(ref, widget.workspaceId, widget.template.id,
        choices: selected.contains(TemplateGroup.pricingCredits.wire));
    if (!mounted) return;
    // What did not arrive and what is still to be done, with the way to its page.
    final route = await showConfigurationRefusals(
        context, result.refused, ConfigurationOrigin.template, needs: left.needs, ready: left.ready);
    if (!mounted) return;
    final router = route == null ? null : GoRouter.of(context);
    Navigator.of(context).pop(count);
    if (route != null) unawaited(router!.push<void>(route));
  }

  /// The row of the group [g]: its state, the rows that stay as they are here, and the functions it switches.
  Widget _groupRow(
    AppLocalizations l10n,
    TemplateGroupPreview g,
    Set<String> selected,
    Map<WorkspaceFeature, WorkspaceFeature> unmet,
  ) {
    // The rows say why themselves; that the price list is replaced is about the group, not about a row.
    final whole = g.reason?.split(',').contains(_feeScheduleReplaced) ?? false;
    return _GroupRow(
      key: ValueKey('template-group-${g.wire}'),
      title: templateGroupLabel(l10n, g.group),
      state: [
        stateLabel(l10n, g.state),
        if (g.customized) l10n.libraryCustomizedHere,
        if (!g.arrives.isEmpty) contentsWords(l10n, g.arrives),
      ].join(' · '),
      reason: whole ? l10n.libraryReasonFeeSchedule : (g.notes.isEmpty ? reasonText(l10n, g.reason) : null),
      notes: [
        for (final n in g.notes)
          if (!whole || n.reason != TemplateRowReason.unknown) configurationRowSentence(l10n, n),
        if (g.comesAgain.isNotEmpty) l10n.libraryComesAgain(g.comesAgain.join(', ')),
      ],
      enabled: g.selectable && !_busy,
      value: g.selectable ? selected.contains(g.wire) : null,
      onChanged: (on) => setState(() => on ? selected.add(g.wire) : selected.remove(g.wire)),
      // The functions this group switches, by process.
      detail: g.featureChanges.isEmpty
          ? null
          : _ProcessChanges(groups: processViewOf(g.featureChanges), wire: g.wire, unmet: unmet),
    );
  }

  /// What the ticked parts [selected] bring and this business does not take, above the button.
  List<Widget> _leftOut(TemplatePreview preview, Set<String> selected) => [
        if (preview.leftOutOf(selected) case final refused when refused.isNotEmpty)
          ConfigurationLeftList(
            key: const ValueKey('template-apply-left'),
            refused: refused,
            origin: ConfigurationOrigin.template,
          ),
        const SizedBox(height: AppSpacing.md),
      ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return SafeArea(
      child: FutureBuilder<TemplatePreview>(
        future: _preview,
        builder: (context, snap) {
          if (snap.hasError) {
            return Padding(
              padding: AppSpacing.gutterAll,
              child: ReadFailureBanner(
                error: snap.error!,
                onRetry: () => setState(() => _preview = _readPreview()),
              ),
            );
          }
          final preview = snap.data;
          if (preview == null) {
            return const SizedBox(height: KitMetrics.loadingSlotSheet, child: LoadingView());
          }
          final selected = _selected ??= {
            for (final g in preview.groups)
              if (g.selectedByDefault) g.wire,
          };
          final count = preview.changesFor(selected);
          final anythingToApply = preview.groups.any((g) => g.selectable);
          // #1657 — a feature switched on whose prerequisite stays off is
          // not working; the flips of every ticked group count together.
          final currentOn = ref.watch(enabledFeaturesSyncProvider);
          final ticked = {
            for (final g in preview.groups)
              if (selected.contains(g.wire)) ...g.featureChanges,
          };
          // A group's own flips always count, with whatever else is ticked.
          Map<WorkspaceFeature, WorkspaceFeature> unmetFor(Map<String, bool> own) =>
              unmetPrerequisites({...ticked, ...own}, currentOn);
          return SingleChildScrollView(
            padding: AppSpacing.gutterAll,
            child: Column(
              key: const ValueKey('template-apply-sheet'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.libraryPreviewTitle(templateName(l10n, widget.template)),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                if (!preview.applicable)
                  InlineBanner(
                    key: const ValueKey('template-apply-not-supported'),
                    icon: Icons.block,
                    text: [
                      l10n.libraryNotSupported,
                      if (preview.reason != null) preview.reason!,
                    ].join(' '),
                  )
                else ...[
                  if (preview.compatibility == TemplateCompatibility.partial)
                    InlineBanner(
                      key: const ValueKey('template-apply-partial'),
                      icon: Icons.info_outline,
                      severity: InlineBannerSeverity.info,
                      text: l10n.libraryPartial,
                    ),
                  if (!anythingToApply)
                    Text(
                      l10n.libraryNothingToApply,
                      key: const ValueKey('template-apply-nothing'),
                    ),
                  for (final g in preview.lookFirst)
                    _groupRow(l10n, g, selected, unmetFor(g.featureChanges)),
                  ..._leftOut(preview, selected),
                  FilledButton(
                    key: const ValueKey('library-apply-confirm'),
                    onPressed: count == 0 || _busy
                        ? null
                        : () => _apply(l10n, preview),
                    child: Text(l10n.libraryApplyChanges(count)),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    super.key,
    required this.title,
    required this.state,
    required this.reason,
    required this.enabled,
    required this.value,
    required this.onChanged,
    this.notes = const [],
    this.detail,
  });

  /// One sentence for each row that stays as it is here.
  final List<String> notes;

  final String title;
  final String state;
  final String? reason;
  final bool enabled;

  /// Shown under the row: what the group changes, in business terms.
  final Widget? detail;

  /// Null when the group is not selectable at all.
  final bool? value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final subtitle = [state, ?reason].join(' — ');
    final Widget row;
    if (value == null) {
      // #4020 — a fact, not a choice switched off: read as text, nothing to
      // tap.
      row = ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.remove_circle_outline),
        title: Text(title),
        subtitle: Text(subtitle),
      );
    } else {
      row = CheckboxListTile(
        key: const ValueKey('template-apply-sheet-checkbox-list-tile'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(title),
        subtitle: Text(subtitle),
        value: value,
        onChanged: enabled ? (v) => onChanged(v ?? false) : null,
      );
    }
    if (detail == null && notes.isEmpty) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        for (final note in notes)
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.xl, bottom: AppSpacing.xs),
            child: Text(note),
          ),
        ?detail,
      ],
    );
  }
}

/// #1330 — the same change-set the server will apply, grouped by the
/// business process each flip belongs to. Read-only: the group above is
/// what gets ticked, a process is where a flip is shown.
class _ProcessChanges extends ConsumerWidget {
  const _ProcessChanges({required this.groups, required this.wire, this.unmet = const {}});

  final List<ProcessChangeGroup> groups;
  final String wire;
  final Map<WorkspaceFeature, WorkspaceFeature> unmet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // #2454 — switched on, but not available in the workspace's country.
    final unavailable = unavailableInCountry(
      {for (final g in groups) for (final c in g.changes) c.feature.name: c.enabled},
      ref.watch(currentWorkspaceProvider).value?.countryCode,
    );
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.xl,
        bottom: AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final g in groups) ...[
            Text(
              g.processKey == null
                  ? (l10n.libraryProcessTechnical)
                  : processLabel(l10n, g.processKey!),
              key: ValueKey('template-process-$wire-${g.processKey ?? 'technical'}'),
              style: theme.textTheme.labelLarge,
            ),
            for (final c in g.changes)
              Text(
                c.enabled
                    ? (l10n.libraryProcessOn(featureName(l10n, c.feature)))
                    : (l10n.libraryProcessOff(featureName(l10n, c.feature))),
                key: ValueKey('template-process-feature-${c.feature.name}'),
                style: theme.textTheme.bodySmall,
              ),
            for (final c in g.changes)
              if (c.enabled && unmet[c.feature] != null)
                Text(
                  l10n.libraryFeatureNeeds(featureName(l10n, c.feature), featureName(l10n, unmet[c.feature]!)),
                  key: ValueKey('template-feature-blocked-${c.feature.name}'),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                ),
            for (final c in g.changes)
              if (unavailable.contains(c.feature))
                Text(
                  l10n.libraryFeatureNotApplicable(featureName(l10n, c.feature)),
                  key: ValueKey('template-feature-unavailable-${c.feature.name}'),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                ),
            const SizedBox(height: AppSpacing.xs),
          ],
        ],
      ),
    );
  }
}

/// Why applying a template skipped a part: the fee schedule would be replaced whole.
const _feeScheduleReplaced = 'fee_schedule_replaced_whole';
