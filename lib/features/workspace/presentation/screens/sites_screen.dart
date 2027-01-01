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
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../plan/presentation/widgets/floor_site_list.dart';
import '../../domain/site.dart';
import '../../domain/workspace.dart';
import '../../providers/workspace_providers.dart';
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
            Flexible(child: SingleChildScrollView(child: FloorSiteList(sites: [for (final s in rows) (id: s.id, name: s.name, isDefault: s.isDefault)]))),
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
          sortKey: (s) => s.name,
          cell: (_, s) => Text(s.name, key: ValueKey('site-${s.id}'), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(id: 'address', label: l10n.addressTitle, rank: 1, flex: 4, cell: (_, s) => Text(address(s))),
        RecordColumn(id: 'legal', label: l10n.siteLegalId, kind: RecordColumnKind.documentNumber, rank: 2, flex: 2, staysBeside: false, cell: (_, s) => Text(s.legalId)),
        RecordColumn(
          id: 'state',
          label: l10n.masterListState,
          kind: RecordColumnKind.state,
          rank: 0,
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
    ref.invalidate(sitesProvider);
    await savedTo(ref, const ['levels']);
    if (!context.mounted) return;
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
