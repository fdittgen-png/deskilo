// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1923 A — Web-BI: the registered analytics modules, grouped by area.
// Areas without a module are not shown; each module renders its own
// consumer, which the server authorizes again.
//
// #1923 B — one toolbar above every module, one context in the address
// (so Back, Forward, Reload and a shared link restore it). An address
// that does not parse is refused and nothing is read.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/language_words.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/dashboard_grid.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_class_scope.dart';
import '../../domain/bi_modules.dart';
import '../../domain/bi_query.dart';
import '../../domain/bi_report_definition.dart' show BiReportDefinition;
import '../../domain/bi_saved_view.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/bi_providers.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/bi_export_sheet.dart';
import '../widgets/bi_how_counted.dart';
import '../widgets/bi_module_section.dart';
import '../widgets/bi_report_section.dart';
import '../widgets/bi_toolbar.dart';
import '../widgets/bi_views_bar.dart';

/// The narrowest an analysis is drawn on the page's grid.
@visibleForTesting
// content-fit: an analysis card already works at 336 dp, its width on a 360 dp phone
const double biAnalysisMinWidth = 340;

String _biAreaName(AppLocalizations l10n, BiArea area) => switch (area) {
  BiArea.overview => l10n.biAreaOverview,
  BiArea.capacity => l10n.biAreaCapacity,
  BiArea.people => l10n.biAreaPeople,
  BiArea.finance => l10n.biAreaFinance,
  BiArea.projects => l10n.projectsMenu,
  BiArea.treasury => l10n.biAreaTreasury,
  BiArea.operations => l10n.biAreaOperations,
  BiArea.planning => l10n.biAreaPlanning,
  BiArea.saved => l10n.biAreaSaved,
};

class BiScreen extends ConsumerWidget {
  const BiScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // Fetched as the page opens: a changed choice of analyses looks for the
    // person's own view under its name in every language.
    ref.watch(everyLanguageWordsProvider);
    final modules = visibleBiModules(
      ref.watch(enabledFeaturesSyncProvider),
      ref.watch(myPermissionsProvider),
    );
    final params = GoRouterState.of(context).uri.queryParameters;
    // #1923 C — `saved` names the open view (or `standard`); the rest is
    // the analysis itself.
    final saved = params['saved'];
    final query = saved != null && !_savedId.hasMatch(saved)
        ? null
        : BiQueryContext.tryParse(Map.of(params)..remove('saved'));
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    // go: the address IS the analysis — Reload and a shared link restore
    // it, and the browser's Back and Forward step through what was asked.
    void go(BiQueryContext next, String? savedId) {
      final q = {...next.toQuery(), 'saved': ?savedId};
      context.go(
        Uri(path: '/bi', queryParameters: q.isEmpty ? null : q).toString(),
      );
    }

    void ask(BiQueryContext next) {
      go(next, saved);
      // #4340 -- a change of the analyses shown is remembered as the person's own default
      _AnalysesDefault.keep(context, ref, workspaceId, query?.cards, next.cards);
    }
    final today = WorkspaceTime.dateOf(ref.watch(clockProvider).now());
    final visibleIds = {for (final m in modules) m.id};

    // A bare /bi opens the reader's default view (theirs, else the
    // team's); until the list is known nothing is read.
    if (params.isEmpty && workspaceId != null) {
      final views = ref.watch(biViewsProvider(workspaceId));
      if (views.isLoading) return const Scaffold(body: LoadingView());
      final chosen = defaultView(views.value ?? const []);
      final check = chosen?.check(visibleIds).query;
      if (chosen != null && check != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) go(check, chosen.id);
        });
        return const Scaffold(body: LoadingView());
      }
    }
    final cards = query?.cards ?? const <String>[];
    final shown = _shownModules(cards, modules);
    // each card under the filters of the open report, as its export has them
    final pageCards = biPageCards(shown, _openReport(ref, workspaceId, saved));
    final unavailable = cards.where((c) => !visibleIds.contains(c)).length;
    return Scaffold(
      appBar: pageBar(context,
        title: l10n.biTitle,
        // Opened from an address (or after a toolbar change) there is no
        // page below: offer the way home instead of a dead end.
        leading: context.canPop()
            ? null
            : IconButton(
                key: const ValueKey('bi-home'),
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                icon: const Icon(Icons.arrow_back),
                onPressed: () => context.go(Routes.reserve),
              ),
      ),
      body: DashboardScrollView(
        key: const ValueKey('bi-page'),
        header: [
          if (query == null)
            _InvalidAddress(
              onReset: () => go(BiQueryContext.standard, 'standard'),
            )
          else ...[
            if (workspaceId != null)
              BiViewsBar(
                workspaceId: workspaceId,
                query: query,
                openId: saved,
                visibleModules: visibleIds,
                today: today,
                onOpen: (view, q) => go(q, view?.id ?? 'standard'),
              ),
            if (workspaceId != null)
              BiReportSection(
                workspaceId: workspaceId,
                query: query,
                openId: saved,
                visibleModules: visibleIds,
                onOpen: (view, q) => go(q, view?.id ?? 'standard'),
              ),
          ],
        ],
        // The analysis' one context stays in view while its figures scroll.
        filterBar: query == null
            ? null
            : FilterBar(
                key: const ValueKey('bi-filter-bar'),
                filters: BiToolbar(
                  key: const ValueKey('bi-bi-toolbar'),
                  query: query,
                  modules: modules,
                  today: today,
                  showsPeople: ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewPersonalData),
                  onChanged: ask,
                  cardTitle: (id) => biModuleViews[id]?.title(l10n) ?? id,
                ),
                actions: [
                  if (workspaceId != null && shown.isNotEmpty)
                    BiExportActions(
                      workspaceId: workspaceId,
                      openId: saved,
                      query: query,
                      modules: shown,
                      cards: pageCards,
                    ),
                ],
              ),
        padding: const EdgeInsets.only(
          left: AppSpacing.md,
          right: AppSpacing.md,
          bottom: AppSpacing.md,
        ),
        children: [
          if (query != null)
            _Analyses(workspaceId: workspaceId, shown: pageCards, query: query, unavailable: unavailable),
        ],
      ),
    );
  }
}

/// The open report of [workspaceId], by the id the address carries; null when it opens none.
BiReportDefinition? _openReport(WidgetRef ref, String? workspaceId, String? saved) {
  if (workspaceId == null || saved == null) return null;
  final views = ref.watch(biViewsProvider(workspaceId)).value ?? const []; // empty-ok: the bar of the views says that they were not read
  return views.where((v) => v.id == saved).firstOrNull?.definition?.report;
}

/// The analyses the page shows: the chosen ones in the chosen order, or every one by area.
List<BiModule> _shownModules(List<String> cards, List<BiModule> modules) => cards.isEmpty
    ? [
        for (final area in BiArea.values) ...modules.where((m) => m.area == area),
      ]
    : [for (final c in cards) ...modules.where((m) => m.id == c)];

/// #4340 -- the names the person's own default view goes by, in each language: found again whatever
/// language it was made in. Throws while one of them cannot be fetched: asked without its name, the
/// view would be made a second time.
Future<Set<String>> _defaultNames() async => {
  for (final words in await loadEveryLanguage()) words.biDefaultViewName,
};

/// #4340 -- keeps the person's own default in step with the analyses they chose, and says when it
/// could not (never silent).
abstract final class _AnalysesDefault {
  static void keep(BuildContext context, WidgetRef ref, String? workspaceId, List<String>? before, List<String> after) {
    if (workspaceId == null) return;
    final l10n = context.l10n;
    final actions = ref.read(biViewActionsProvider);
    Future<bool> keepThem() async {
      try {
        return await actions.keepCards(
          workspaceId,
          before: before ?? const [],
          after: after,
          name: l10n.biDefaultViewName,
          knownNames: await _defaultNames(),
        );
      } on Object catch (e, st) {
        TraceLogger.instance.error('workspace', 'the default view was not kept', error: e, stackTrace: st);
        return false;
      }
    }

    unawaited(
      keepThem().then((kept) {
        if (!kept && context.mounted) AppSnack.error(context, l10n.commonSaveFailed);
      }),
    );
  }
}

/// The analyses on the page's grid, under the heading of their area, after
/// the count of the chosen ones the reader may not see; below them, once,
/// how they are counted.
class _Analyses extends StatelessWidget {
  const _Analyses({
    required this.workspaceId,
    required this.shown,
    required this.query,
    required this.unavailable,
  });

  /// Null until the business is known: no card reads before it either.
  final String? workspaceId;
  final List<BiPageCard> shown;
  final BiQueryContext query;
  final int unavailable;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = Theme.of(context).textTheme.titleMedium;
    // A table or a chart lays its rows out beside the compared period: it
    // takes two columns where the grid has them.
    final span = query.view == BiView.dashboard ? 1 : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (unavailable > 0)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: Text(
              l10n.biCardsUnavailable(unavailable),
              key: const ValueKey('bi-cards-unavailable'),
            ),
          ),
        for (final (area, inArea, run) in _byArea(shown)) ...[
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.md,
              bottom: AppSpacing.sm,
            ),
            child: Text(
              _biAreaName(l10n, area),
              key: ValueKey(run == 1 ? 'bi-area-${area.name}' : 'bi-area-${area.name}-$run'),
              style: style,
            ),
          ),
          DashboardGrid(
            key: ValueKey(run == 1 ? 'bi-grid-${area.name}' : 'bi-grid-${area.name}-$run'),
            minTileWidth: biAnalysisMinWidth,
            children: [
              for (final c in inArea)
                DashboardTile(
                  span: span,
                  child: BiModuleSection(module: c.module, query: query, card: c),
                ),
            ],
          ),
        ],
        if (workspaceId case final id?)
          BiHowCounted(
            key: const ValueKey('bi-how-counted-section'),
            workspaceId: id,
            modules: [for (final c in shown) if (!c.refused) c.module],
            query: query,
            filters: {for (final c in shown) c.module.id: ?c.filter},
          ),
      ],
    );
  }
}

/// [shown] cut into runs of one area, in the page's order: a chosen order that returns to an area
/// starts a new run under its heading again. Each run says which run of its area it is (1, 2, ...):
/// the headings and the grids are keyed by it, so an order that comes back to an area (dragged
/// between two others) never repeats a key.
List<(BiArea, List<BiPageCard>, int)> _byArea(List<BiPageCard> shown) {
  final runs = <(BiArea, List<BiPageCard>, int)>[];
  final seen = <BiArea, int>{};
  for (final m in shown) {
    if (runs.isNotEmpty && runs.last.$1 == m.module.area) {
      runs.last.$2.add(m);
    } else {
      final area = m.module.area;
      final run = (seen[area] ?? 0) + 1;
      seen[area] = run;
      runs.add((area, [m], run));
    }
  }
  return runs;
}

/// A view id (uuid) or `standard`; anything else is a manipulated
/// address.
final _savedId = RegExp(r'^[A-Za-z0-9-]{1,64}$');

/// An address that does not parse: refused, with the way back.
class _InvalidAddress extends StatelessWidget {
  const _InvalidAddress({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      key: const ValueKey('bi-invalid-address'),
      margin: AppSpacing.mdAll,
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.biInvalidAddress),
            TextButton(
              key: const ValueKey('bi-reset'),
              onPressed: onReset,
              child: Text(l10n.biReset),
            ),
          ],
        ),
      ),
    );
  }
}
