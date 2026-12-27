// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #945 — the workspace's sites: each address, the levels that stand at
// it, and the establishment's registration. The default site carries
// the workspace's address; a level or a member with no site means it.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show InvoiceLegal;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/action_stopped.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/place_seams.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/parties/party_values.dart';
import '../../../../core/places/plan_places.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../plan/domain/floor_sites.dart';
import '../../../plan/domain/level.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../../../plan/providers/floor_sites_provider.dart';
import '../../domain/site.dart';
import '../../domain/workspace.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/floor_site_move.dart';
import '../widgets/site_edit_dialog.dart';

/// The address [workspace] keeps for the business, where a new site starts. Its region is kept with the legal mentions
/// of its invoices.
PostalAddress _addressOf(Workspace workspace) => (
  street: workspace.street,
  postalCode: workspace.postalCode,
  city: workspace.city,
  country: workspace.countryCode,
  subdivision: InvoiceLegal.fromJson(workspace.invoiceLegal).subdivision,
);

class SitesScreen extends ConsumerWidget {
  const SitesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final sites = ref.watch(sitesProvider);
    // #4795 slice 3 -- a Records page: the sites in a table, the worded "Add a site" in the bar; the levels and the
    // site each stands at below them
    return MasterListPage(
      title: l10n.featureMultiSite,
      intro: l10n.sitesIntro,
      create: ListNew(key: const ValueKey('sites-add'), label: l10n.sitesAdd, onPressed: () => _editSite(context, ref, null)),
      table: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 3, child: _table(context, ref, sites)),
          if (sites.value case final rows? when rows.length > 1)
            Flexible(child: SingleChildScrollView(child: _Levels(sites: rows))),
        ],
      ),
    );
  }

  Widget _table(BuildContext context, WidgetRef ref, AsyncValue<List<Site>> sites) {
    final l10n = context.l10n;
    String address(Site s) => s.hasAddress ? s.postalBlock.replaceAll('\n', ' · ') : '';
    final actions = [
      if (ref.watch(placePagesProvider))
        RecordAction<Site>(
          id: 'place',
          label: l10n.placePageOpen,
          icon: Icons.place_outlined,
          onRun: (s) => unawaited(context.push(Routes.place(PlaceKind.site.name, s.id))),
        ),
    ];
    return RecordsTable<Site>(
      tableId: 'sites',
      rows: sites.recordRows,
      state: sites.recordsState,
      error: sites.error,
      onRetry: () => ref.invalidate(sitesProvider),
      keyOf: (s) => s.id,
      searchText: (s) => '${s.name} ${address(s)} ${s.legalId}',
      onOpen: (s) => unawaited(_editSite(context, ref, s)),
      empty: Center(child: Text(l10n.sitesEmpty, key: const ValueKey('sites-none'))),
      rowActions: (_) => actions,
      columns: [
        RecordColumn(
          id: 'name',
          label: l10n.siteName,
          flex: 2,
          hideable: false,
          sortKey: (s) => s.name.toLowerCase(),
          cell: (_, s) => Text(s.name, key: ValueKey('site-${s.id}'), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(id: 'address', label: l10n.addressTitle, flex: 4, cell: (_, s) => Text(address(s))),
        RecordColumn(id: 'legal', label: l10n.siteLegalId, flex: 2, staysBeside: false, cell: (_, s) => Text(s.legalId)),
        RecordColumn(
          id: 'state',
          label: l10n.masterListState,
          staysBeside: false,
          cell: (_, s) => Text(s.isDefault ? l10n.sitesDefault : ''),
        ),
      ],
      cardBuilder: (context, s) => RecordCard<Site>(
        key: ValueKey('site-${s.id}'),
        row: s,
        title: s.name,
        actions: actions,
        keyOf: (action) => ValueKey('site-${action.id}-${s.id}'),
        subtitle: [if (s.isDefault) l10n.sitesDefault, if (s.hasAddress) address(s), if (s.legalId.isNotEmpty) s.legalId]
            .join('\n'),
      ),
    );
  }

  Future<void> _editSite(BuildContext context, WidgetRef ref, Site? site) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final result = await showSiteForm(
      context,
      site: site,
      workspaceId: workspace.id,
      home: _addressOf(workspace),
    );
    if (result == null || !context.mounted) return;
    final repo = ref.read(workspaceRepositoryProvider);
    final ok = await _movingFloors(
      context,
      ref.read(floorMoveRefusalProvider),
      message: 'site save failed',
      action: () async {
        if (result.delete) {
          await repo.deleteSite(result.draft.id);
          return;
        }
        await repo.upsertSite(workspace.id, result.draft, isNew: site == null);
      },
    );
    if (!context.mounted) return;
    ref
      ..invalidate(sitesProvider)
      ..invalidate(floorSitesProvider)
      ..invalidate(levelsProvider);
    if (ok && !result.delete) {
      AppSnack.success(context, l10n.siteSaved);
    }
  }
}

/// Runs an [action] that may bring a floor to another site and answers whether it was done. When a lease keeps the floor where
/// it is, the page says so with [wordsOf] instead of the general failure.
Future<bool> _movingFloors(
  BuildContext context,
  String? Function(BuildContext context, Object error) wordsOf, {
  required String message,
  required Future<void> Function() action,
}) async {
  String? refused;
  final ok = await runGuarded(
    context,
    domain: 'workspace',
    message: message,
    errorText: context.l10n.workspaceGenericError,
    action: () async {
      try {
        await action();
      } on Object catch (e, st) {
        if (context.mounted) refused = wordsOf(context, e);
        if (refused != null) Error.throwWithStackTrace(const ActionStopped('a lease covers the floor already'), st);
        rethrow;
      }
    },
  );
  if (refused case final why? when context.mounted) AppSnack.error(context, why);
  return ok;
}

/// The levels, each with the site it stands at: picked here, a level with no site of its own is at the default one.
class _Levels extends ConsumerWidget {
  const _Levels({required this.sites});

  final List<Site> sites;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(levelsProvider);
    if (read case AsyncError(:final error)) {
      // a failed levels read says so, with Try again; it never reads as "no level to place"
      return ReadFailureBanner(
        key: const ValueKey('sites-levels-failed'),
        error: error,
        onRetry: () => ref.invalidate(levelsProvider),
      );
    }
    final daysRead = ref.watch(floorSitesProvider);
    if (daysRead case AsyncError(:final error)) {
      // without the days no floor is moved: the form could not say from when a move may count
      return ReadFailureBanner(
        key: const ValueKey('sites-days-failed'),
        error: error,
        onRetry: () => ref.invalidate(floorSitesProvider),
      );
    }
    final days = daysRead.value;
    final levels = read.value;
    if (levels == null || levels.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('sites-levels'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        Text(l10n.sitesLevels, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: AppSpacing.sm),
        for (final level in levels) ..._level(context, ref, level, days),
      ],
    );
  }

  /// One floor with the choice of its site, and below it the sites it had. Without [days] nothing can be chosen yet.
  List<Widget> _level(BuildContext context, WidgetRef ref, Level level, FloorSites? days) => [
    ListTile(
      key: ValueKey('site-level-${level.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(level.name),
      trailing: AppCompactDropdown<String>(
        key: ValueKey('site-level-pick-${level.id}'),
        semanticLabel: level.name,
        value: _named(level),
        items: [for (final s in sites) (s.isDefault ? '' : s.id, s.name)],
        onChanged: days == null ? null : (v) => _move(context, ref, level, v, days),
      ),
    ),
    if (days != null) FloorEarlierSites(levelId: level.id, days: days),
  ];

  /// The site [level] names itself, empty for the default one.
  String _named(Level level) => sites.any((s) => s.id == level.siteId && !s.isDefault) ? level.siteId! : '';

  /// Asks from when [level] belongs to the site [picked], empty for the default one, and moves it.
  Future<void> _move(BuildContext context, WidgetRef ref, Level level, String picked, FloorSites days) async {
    final site = sites.where((s) => picked.isEmpty ? s.isDefault : s.id == picked).firstOrNull;
    if (picked == _named(level) || site == null) return;
    final moved = await showFloorSiteMove(
      context,
      level: level,
      siteName: site.name,
      days: days,
      wordsOf: ref.read(floorMoveRefusalProvider),
      move: (from) =>
          ref.read(floorPlanRepositoryProvider).setLevelSite(level.id, picked.isEmpty ? null : picked, from: from),
    );
    if (!moved || !context.mounted) return;
    ref
      ..invalidate(levelsProvider)
      ..invalidate(floorSitesProvider);
  }
}
