// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of the sites side by side, for whole months: what each site brought in, cost and was used, what no site is named
// for and how to place it. No sum over figures of different kinds: sales with and without tax and hours do not add up.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/place_seams.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/dashboard_grid.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/bi_query.dart' show BiGrain, BiPeriod;
import '../../domain/kpi_contract.dart' show KpiForbidden;
import '../../providers/site_figures_providers.dart';
import '../../providers/workspace_providers.dart';
import '../site_figure_words.dart';
import '../widgets/bi_toolbar.dart' show biPeriodLabel;
import '../widgets/cost_allocation_editor.dart' show CostAllocationRulesDialog;
import '../widgets/site_figures_table.dart';

/// The page of the figures of the sites.
class SiteFiguresPage extends ConsumerStatefulWidget {
  const SiteFiguresPage({super.key});

  @override
  ConsumerState<SiteFiguresPage> createState() => _SiteFiguresPageState();
}

class _SiteFiguresPageState extends ConsumerState<SiteFiguresPage> {
  /// The months asked for; the current month until the person chooses.
  BiPeriod? _chosen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final today = ref.watch(businessDateOfProvider)(ref.watch(clockProvider).now());
    final period = _chosen ?? BiPeriod.containing(BiGrain.month, today);
    final workspaceId = ref.watch(currentWorkspaceProvider).settled?.id;
    final open = ref.watch(siteFiguresOpenProvider);
    // while the sites are read, nothing says yet that there is only one
    final several = (ref.watch(sitesProvider).settled?.length ?? 2) > 1;
    final nothing = switch (open.isEmpty) {
      true => l10n.siteFiguresNoneOpen,
      false => several ? null : l10n.siteFiguresOneSite,
    };
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.siteFiguresTitle,
        actions: [HelpDot(l10n.siteFiguresTitle, anchor: HelpAnchor.spaceSiteFigures)],
      ),
      body: nothing != null
          ? EmptyState(key: const ValueKey('site-figures-none'), icon: Icons.compare_arrows, title: nothing)
          : DashboardScrollView(
              key: const ValueKey('site-figures-page'),
              filterBar: FilterBar(
                filters: _PeriodControl(
                  key: const ValueKey('site-figures-period-control'),
                  period: period,
                  today: today,
                  onChanged: (next) => setState(() => _chosen = next),
                ),
              ),
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [if (workspaceId != null) _Read(asked: (workspaceId: workspaceId, period: period), open: open)],
            ),
    );
  }
}

/// How long the period is, and the one before and after; never past the one that runs.
class _PeriodControl extends StatelessWidget {
  const _PeriodControl({super.key, required this.period, required this.today, required this.onChanged});

  final BiPeriod period;
  final DateTime today;
  final ValueChanged<BiPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final words = MaterialLocalizations.of(context);
    final runs = period.distanceTo(BiPeriod.containing(period.grain, today)) <= 0;
    final control = Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          // content-fit: the longest of the three lengths in any language, beside its arrow
          width: 200,
          child: AppDropdownField<BiGrain>(
            key: const ValueKey('site-figures-grain'),
            label: l10n.biGrain,
            value: period.grain,
            items: [
              (BiGrain.month, l10n.reserveMonthView),
              (BiGrain.quarter, l10n.biGrainQuarter),
              (BiGrain.year, l10n.numberSequenceDateYear),
            ],
            onChanged: (grain) {
              if (grain != null && grain != period.grain) onChanged(BiPeriod.containing(grain, today));
            },
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: const ValueKey('site-figures-previous'),
              tooltip: words.previousPageTooltip,
              icon: const Icon(Icons.chevron_left),
              onPressed: () => onChanged(period.shift(-1)),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Text(
                  biPeriodLabel(period, l10n, appFormatOf(context).locale),
                  key: const ValueKey('site-figures-period'),
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('site-figures-next'),
              tooltip: words.nextPageTooltip,
              icon: const Icon(Icons.chevron_right),
              onPressed: runs ? null : () => onChanged(period.shift(1)),
            ),
          ],
        ),
      ],
    );
    // the bar has no room of its own, and the label of the field stands on its upper edge
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      child: control,
    );
  }
}

/// The answer for [asked]: the notes, the figures, what they count and what is not placed.
class _Read extends ConsumerWidget {
  const _Read({required this.asked, required this.open});

  final SiteFiguresQuestion asked;

  /// What this person may read now. A figure they lost goes at once, before the next answer is here.
  final Set<SiteFigure> open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(siteFiguresProvider(asked));
    return AsyncReadBody<SiteFigures>.part(
      value: read,
      retryKey: const ValueKey('site-figures-retry'),
      refusal: (error) => error is KpiForbidden ? l10n.siteFiguresNoneOpen : null,
      onRetry: () => ref.invalidate(siteFiguresProvider(asked)),
      data: (answer) {
        final figures = [
          for (final figure in SiteFigure.values)
            if (answer.figures.containsKey(figure) && open.contains(figure == SiteFigure.roomHours ? SiteFigure.hours : figure))
              figure,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            _Notes(answer: answer, figures: figures),
            SiteFiguresTable(read: answer, figures: figures),
            _NotPlaced(answer: answer, figures: figures),
            KitCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.xs,
                children: [
                  Text(l10n.siteFiguresMeaning, style: Theme.of(context).textTheme.titleMedium),
                  for (final figure in figures)
                    _Said(
                      key: ValueKey('site-figures-help-${figure.name}'),
                      name: siteFigureName(l10n, figure),
                      text: siteFigureHelp(l10n, figure),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// What to know before the figures are compared: nothing happened, the period runs, an amount is missing, an earlier day.
class _Notes extends StatelessWidget {
  const _Notes({required this.answer, required this.figures});

  final SiteFigures answer;
  final List<SiteFigure> figures;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final partly = [
      for (final figure in figures)
        if (answer.figures[figure]!.partly) siteFigureName(l10n, figure),
    ];
    final notes = [
      if (answer.isEmpty) ('empty', l10n.siteFiguresEmpty),
      if (answer.notOver) ('not-over', l10n.siteFiguresNotOver),
      if (partly.isNotEmpty) ('partly', l10n.siteFiguresPartly(partly.join(', '))),
      if (answer.takenOverOn case final day?)
        ('taken-over', l10n.siteFiguresTakenOver(appFormatOf(context).calendarDay(day))),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (key, text) in notes) QuietLine(text, key: ValueKey('site-figures-note-$key'), icon: Icons.info_outline),
      ],
    );
  }
}

/// Why something stands at no site, figure by figure, with the form that places it for whoever may use it.
class _NotPlaced extends ConsumerWidget {
  const _NotPlaced({required this.answer, required this.figures});

  final SiteFigures answer;
  final List<SiteFigure> figures;

  /// The form that places [figure], or null where nobody can; [adds] are the uses this person may give a place.
  (String, VoidCallback)? _way(BuildContext context, SiteFigure figure, Set<String> adds) {
    final l10n = context.l10n;
    return switch (figure) {
      SiteFigure.classes when adds.contains('classes') => (
        l10n.siteFiguresFixClasses,
        () => unawaited(context.push(Routes.sessionRooms)),
      ),
      SiteFigure.goods when adds.contains('goods') => (
        l10n.siteFiguresFixGoods,
        () => unawaited(context.push(Routes.stockPlaces)),
      ),
      SiteFigure.costs when adds.contains('costs') => (
        l10n.siteFiguresFixCosts,
        () => unawaited(showAppDialog<void>(context: context, builder: (_) => const CostAllocationRulesDialog())),
      ),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final adds = {for (final add in ref.watch(placeUseAddsProvider)) add.name};
    final left = figures.where(answer.hasNotPlaced).toList();
    if (left.isEmpty) return const SizedBox.shrink();
    return KitCard(
      key: const ValueKey('site-figures-why'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.xs,
        children: [
          Text(l10n.siteFiguresNotPlaced, style: Theme.of(context).textTheme.titleMedium),
          for (final figure in left) ...[
            Text(
              l10n.siteFiguresNotPlacedMeaning(siteFigureName(l10n, figure), siteFigureNoSite(l10n, figure)),
              key: ValueKey('site-figures-why-${figure.name}'),
            ),
            if (_way(context, figure, adds) case (final label, final open))
              TextButton(key: ValueKey('site-figures-fix-${figure.name}'), onPressed: open, child: Text(label)),
          ],
        ],
      ),
    );
  }
}

/// A figure by its name and what is said of it.
class _Said extends StatelessWidget {
  const _Said({required this.name, required this.text, super.key});

  final String name;
  final String text;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '$name  ', style: const TextStyle().emphasised),
        TextSpan(text: text),
      ],
    ),
  );
}
