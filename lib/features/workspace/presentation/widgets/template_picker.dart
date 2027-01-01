// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/skeleton.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/known_business_kind.dart';
import '../../domain/ready_made.dart';
import '../../domain/workspace_template.dart';
import '../../providers/workspace_providers.dart';
import '../screens/template_detail_screen.dart';
import '../template_words.dart';
import '../workspace_pages.dart';
import 'start_plan_card.dart';

/// "Start from": the plans a new business can start with, as pictures in the page's own scroll, the empty plan first.
///
/// The empty plan stays on offer while the list loads and when it cannot be read: nobody waits for a picture.
///
/// No feature flag: at creation there is no workspace yet to hold one. The server decides which plans are readable.
class TemplatePicker extends ConsumerStatefulWidget {
  const TemplatePicker({super.key, required this.selectedId, required this.onChanged, this.kind, this.country, this.places = true});

  /// The chosen template, null for the empty plan.
  final String? selectedId;
  final ValueChanged<String?> onChanged;

  /// What the business is: the ready-made configurations for it stand first, the rest behind "all".
  final KnownBusinessKind? kind;

  /// Where the business is: a configuration made for another country is not proposed, only found behind "all".
  final String? country;

  /// Whether the business books places, so that starting empty means an empty plan.
  final bool places;

  /// How many plans show before the person asks for all.
  static const firstPlans = 9;

  /// The built-in plans, then the person's own, then the shared and public ones, each group by the name [l10n] shows.
  static List<WorkspaceTemplate> ordered(AppLocalizations l10n, Iterable<WorkspaceTemplate> all) =>
      [...all]..sort((a, b) {
        final byGroup = _group(a.visibility).compareTo(_group(b.visibility));
        return byGroup != 0 ? byGroup : compareNames(templateName(l10n, a), templateName(l10n, b));
      });

  /// The place of a group in [ordered].
  static int _group(TemplateVisibility visibility) => switch (visibility) {
    TemplateVisibility.builtin => 0,
    TemplateVisibility.private => 1,
    TemplateVisibility.shared || TemplateVisibility.public || TemplateVisibility.unknown => 2,
  };

  @override
  ConsumerState<TemplatePicker> createState() => _TemplatePickerState();
}

/// Keeps whether the person asked for all plans.
class _TemplatePickerState extends ConsumerState<TemplatePicker> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final read = ref.watch(workspaceTemplatesProvider);
    final every = TemplatePicker.ordered(l10n, read.value ?? const []);
    final suited = readyMadeFor(every, widget.kind, country: widget.country);
    final plans = [...suited, for (final t in every) if (!suited.contains(t)) t];
    // Where the ready-made one is for another country the empty start stands alone, not beside whatever comes first.
    final elsewhere = suited.isEmpty && readyMadeFor(every, widget.kind).isNotEmpty;
    final first = elsewhere ? 0 : suited.isEmpty ? TemplatePicker.firstPlans : suited.length;
    // A plan chosen among the later ones stays in sight when the person comes back to this step.
    final all = _all || plans.indexWhere((t) => t.id == widget.selectedId) >= first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.onboardingStartFrom, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          role: SemanticsRole.radioGroup,
          container: true,
          explicitChildNodes: true,
          label: l10n.onboardingStartFrom,
          child: _PlanGrid([
            StartPlanCard(
              places: widget.places,
              selected: widget.selectedId == null,
              autofocus: widget.selectedId == null,
              onChosen: () => widget.onChanged(null),
            ),
            for (final plan in all ? plans : plans.take(first)) _card(plan),
          ]),
        ),
        if (read.hasError && !read.hasValue) ...[
          const SizedBox(height: AppSpacing.md),
          ReadFailureBanner(
            key: const ValueKey('template-picker-failed'),
            error: read.error!,
            onRetry: () => ref.invalidate(workspaceTemplatesProvider),
          ),
        ] else if (!read.hasValue) ...[
          const SizedBox(height: AppSpacing.md),
          const _PlansLoading(key: ValueKey('template-picker-loading')),
        ],
        if (!all && plans.length > first) ...[
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              key: const ValueKey('template-picker-show-all'),
              onPressed: () => setState(() => _all = true),
              child: Text(widget.places ? l10n.onboardingShowAllPlans(plans.length) : l10n.onboardingShowAllStarts(plans.length)),
            ),
          ),
        ],
      ],
    );
  }

  /// The card of one stored plan.
  Widget _card(WorkspaceTemplate plan) => StartPlanCard(
    template: plan,
    selected: plan.id == widget.selectedId,
    autofocus: plan.id == widget.selectedId,
    onChosen: () => widget.onChanged(plan.id),
    onDetails: () => templateDetailPage.open<void>(context, TemplateDetailScreen(template: plan)),
  );
}

/// Cards side by side, as many as the window has room for, each row as high as its highest card.
class _PlanGrid extends StatelessWidget {
  const _PlanGrid(this.cards);

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    final columns = switch (WindowClass.of(context)) {
      WindowClass.compact => 1,
      WindowClass.medium => 2,
      _ => 3,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        for (var first = 0; first < cards.length; first += columns)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                for (var i = first; i < first + columns; i++)
                  Expanded(child: i < cards.length ? cards[i] : const SizedBox.shrink()),
              ],
            ),
          ),
      ],
    );
  }
}

/// Three quiet cards where the plans will stand.
class _PlansLoading extends StatelessWidget {
  const _PlansLoading({super.key});

  /// About the height of a drawn plan with its two lines.
  static const _height = 180.0;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.onboardingPlansLoading,
    child: const _PlanGrid([
      SkeletonBlock(height: _height),
      SkeletonBlock(height: _height),
      SkeletonBlock(height: _height),
    ]),
  );
}
