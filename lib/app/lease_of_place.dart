// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet and the page of a place name the running lease that covers it or a part of it, for whoever may read the leases:
// neither what it costs nor whose house it is. The page also records a lease of the place.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/app_format.dart';
import '../core/i18n/format_controller.dart';
import '../core/l10n/context_l10n.dart';
import '../core/navigation/place_seams.dart';
import '../core/places/plan_places.dart';
import '../core/places/plan_places_provider.dart';
import '../features/money/domain/premises_lease.dart';
import '../features/money/presentation/widgets/premises_lease_flow.dart';
import '../features/money/presentation/widgets/premises_lease_sheet.dart';
import '../features/money/providers/business_day_provider.dart';
import '../features/money/providers/premises_lease_providers.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'place_page/place_form.dart';
import 'place_page/place_reach.dart';

/// The running lease that covers one of [places] on [today], and its last day there; null when none does.
@visibleForTesting
({PremisesLease lease, DateTime? last})? leaseCovering(List<PremisesLease> leases, Set<PlaceRef> places, DateTime today) {
  for (final lease in leases) {
    if (lease.status != LeaseStatus.active && lease.status != LeaseStatus.noticeGiven) continue;
    for (final p in lease.places) {
      if (!places.contains(p.ref) || (p.from ?? lease.startsOn).isAfter(today)) continue;
      final ends = [?p.to, ?lease.effectiveEnd]..sort();
      final last = ends.firstOrNull;
      if (last == null || !last.isBefore(today)) return (lease: lease, last: last);
    }
  }
  return null;
}

/// The running leases that cover the place, all it is part of, or a part of it: the one that covers it whole before those of
/// its parts.
final _leaseSaid = FutureProvider.autoDispose.family<PlaceUseSaid?, PlaceRef>((ref, place) async {
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  if (workspaceId == null) return null;
  final today = ref.watch(businessDayProvider);
  final read = ref.watch(premisesLeasesProvider(workspaceId).future);
  final reachRead = placeReachOf(ref, place);
  await Future.wait<Object?>([read, reachRead]);
  final leases = await read, reach = await reachRead;
  if (reach == null) return null;
  // each lease is looked at by itself, over the places that matter here
  final here = [
    for (final lease in leases)
      ?leaseCovering([lease], {
        for (final p in lease.places)
          if (reach.meets(p.id)) p.ref,
      }, today),
  ];
  if (here.isEmpty) return null;
  final whole = here.where((l) => l.lease.places.any((p) => reach.meets(p.id) && (p.ref == place || !reach.holds(p.id))));
  final shown = whole.firstOrNull ?? (here.length == 1 ? here.single : null);
  final above = shown == null ? null : reach.around([for (final p in shown.lease.places) p.id]);
  return PlaceUseSaid(
    text: (context) {
      final l10n = context.l10n;
      if (shown == null) return l10n.placeLeases(here.length);
      final last = shown.last;
      return saidAround(
        context,
        last == null
            ? l10n.leaseOfPlace(shown.lease.premises)
            : l10n.leaseOfPlaceUntil(shown.lease.premises, appFormatOf(context).dates(DateShape.date).format(last)),
        above,
      );
    },
    open: (context, own) => unawaited(_openLease(context, own, shown?.lease.id)),
  );
}, retry: (_, _) => null, name: '_leaseSaid');

/// Opens the lease [leaseId], or all of them.
Future<void> _openLease(BuildContext context, WidgetRef ref, String? leaseId) async {
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (workspace == null) return;
  final held = ref.read(myPermissionsProvider);
  await showPremisesLeaseSheet(
    context,
    workspace.id,
    currencyCode: workspace.currencyCode,
    canManage: held.contains(WorkspacePermission.manageLease),
    canMatch: held.contains(WorkspacePermission.managePurchases),
    leaseId: leaseId,
  );
}

/// The lease of a place.
final PlaceUse leaseHere = PlaceUse(said: _leaseSaid.call, again: (ref) => ref.invalidate(premisesLeasesProvider));

/// Records the lease of a place. One that covers it already is opened instead: two leases never cover the same place.
final PlaceUseAdd addLeaseHere = PlaceUseAdd(
  name: 'lease',
  icon: Icons.apartment_outlined,
  label: (l10n) => l10n.placeAddLease,
  offers: (place) => place.kind != PlaceKind.unknown,
  open: (context, ref, place) => withRead(context, ref, _coveringProvider(place.ref), (workspace, there) async {
    if (there != null) return _openLease(context, ref, there);
    await showLeaseFlow(
      context,
      workspace.id,
      currencyCode: workspace.currencyCode,
      place: LeasePlace(kind: place.kind.name, id: place.id, name: place.name, path: place.path.split(PlanPlaces.pathMark)),
    );
    if (context.mounted) ref.invalidate(premisesLeasesProvider);
  }),
);

/// The read of the lease that covers all of [place] today, by its id.
FutureProvider<String?> Function(String workspaceId) _coveringProvider(PlaceRef place) =>
    (_) => _coveringLease(place);

/// The id of the running lease that covers all of a place, itself or with what it is part of; null when there is none.
final _coveringLease = FutureProvider.autoDispose.family<String?, PlaceRef>((ref, place) async {
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  if (workspaceId == null) return null;
  final today = ref.watch(businessDayProvider);
  final read = ref.watch(premisesLeasesProvider(workspaceId).future);
  final planRead = ref.watch(planPlacesProvider.future);
  await Future.wait<Object?>([read, planRead]);
  final plan = await planRead, at = plan[place];
  return leaseCovering(await read, {place, if (at != null) for (final up in plan.above(at)) up.ref}, today)?.lease.id;
}, retry: (_, _) => null, name: '_coveringLease');
