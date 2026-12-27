// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of a place names the running lease that covers it, for whoever may read the leases: neither what it costs nor whose
// house it is.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/app_format.dart';
import '../core/i18n/format_controller.dart';
import '../core/l10n/context_l10n.dart';
import '../core/places/plan_places.dart';
import '../core/places/plan_places_provider.dart';
import '../core/state/settled_value.dart';
import '../core/ui/async_read_body.dart';
import '../features/money/domain/premises_lease.dart';
import '../features/money/presentation/widgets/premises_lease_sheet.dart';
import '../features/money/providers/business_day_provider.dart';
import '../features/money/providers/premises_lease_providers.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';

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

/// The line about the lease of [place], itself or what it is part of, which opens that lease. Nothing where none covers it.
class LeaseOfPlace extends ConsumerWidget {
  const LeaseOfPlace({required this.place, super.key});

  final PlaceRef place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (workspace == null) return const SizedBox.shrink();
    final leases = ref.watch(premisesLeasesProvider(workspace.id)).settledRead;
    final plan = ref.watch(planPlacesProvider).settledRead;
    if ((leases.hasError && !leases.hasValue) || (plan.hasError && !plan.hasValue)) {
      return ReadFailureBanner(
        error: leases.error ?? plan.error!,
        onRetry: () => ref
          ..invalidate(premisesLeasesProvider(workspace.id))
          ..invalidate(planPlacesProvider),
      );
    }
    if ((leases.value, plan.value) case (final leases?, final plan?)) {
      final at = plan[place];
      final found = leaseCovering(
        leases,
        {place, if (at != null) for (final up in plan.above(at)) up.ref},
        ref.watch(businessDayProvider),
      );
      if (found != null) return _line(context, ref, found.lease, found.last, workspace.id, workspace.currencyCode);
    }
    return const SizedBox.shrink();
  }

  /// The line of [lease] with its [last] day, which opens it.
  Widget _line(BuildContext context, WidgetRef ref, PremisesLease lease, DateTime? last, String workspaceId, String currency) {
    final l10n = context.l10n;
    final held = ref.watch(myPermissionsProvider);
    return ListTile(
      key: const ValueKey('place-lease'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.apartment_outlined),
      title: Text(
        last == null
            ? l10n.leaseOfPlace(lease.premises)
            : l10n.leaseOfPlaceUntil(lease.premises, appFormatOf(context).dates(DateShape.date).format(last)),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => unawaited(
        showPremisesLeaseSheet(
          context,
          workspaceId,
          currencyCode: currency,
          canManage: held.contains(WorkspacePermission.manageLease),
          canMatch: held.contains(WorkspacePermission.managePurchases),
          leaseId: lease.id,
        ),
      ),
    );
  }
}
