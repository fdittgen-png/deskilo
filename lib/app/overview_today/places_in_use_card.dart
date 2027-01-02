// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- Places in use now on the Overview: per kind of place (seats, meeting
// rooms, parking), how many are reserved or checked in right now out of how many
// can be booked, read with the same seat-state rule the plan paints with
// (seatStateAt). "Plan" opens Reserve. Composed in lib/app beside Today's
// bookings; the Overview reaches it through overviewTodayCardsProvider.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:go_router/go_router.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/business_calendar.dart';
import '../../core/time/clock.dart';
import '../../features/plan/domain/floor_plan.dart';
import '../../features/plan/domain/level.dart';
import '../../features/plan/domain/seat.dart';
import '../../features/plan/providers/floor_plan_providers.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/domain/seat_state_logic.dart';
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';
import '../route_access.dart' show mayOpen;
import 'today_read_failure.dart';

/// Per kind, the places of [plans] that can be booked at [now] (not blocked), and how many of them [bookings]
/// reserve or occupy at [now] -- the plan's own seat-state rule, whole-desk, whole-office and whole-level bookings
/// included. A kind the plans do not hold is absent.
@visibleForTesting
Map<ResourceKind, ({int used, int bookable})> placesInUseAt(Iterable<FloorPlan> plans, List<Reservation> bookings, DateTime now) {
  final out = <ResourceKind, ({int used, int bookable})>{};
  for (final plan in plans) {
    for (final seat in plan.seats) {
      if (seat.isBlockedAt(now)) continue;
      final state = seatStateAt(plan: plan, seat: seat, reservations: bookings, myMemberId: null, at: now);
      final inUse = state == SeatState.reserved || state == SeatState.occupied;
      final was = out[seat.resourceKind] ?? (used: 0, bookable: 0);
      out[seat.resourceKind] = (used: was.used + (inUse ? 1 : 0), bookable: was.bookable + 1);
    }
  }
  return out;
}

/// The words of a kind of place, counted.
String _kindWords(AppLocalizations l10n, ResourceKind kind) => switch (kind) {
  ResourceKind.seat => l10n.overviewPlacesSeats,
  ResourceKind.room => l10n.overviewPlacesRooms,
  ResourceKind.parking => l10n.overviewPlacesParking,
};

/// The places of [workspaceId] in use now, per kind.
class PlacesInUseCard extends ConsumerWidget {
  const PlacesInUseCard({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final now = ref.watch(clockProvider).now();
    final day = dayKeyOf(businessDayOf(ref.watch(businessCalendarProvider), now));
    final bookings = ref.watch(reservationsForDayProvider(day));
    final levels = ref.watch(levelsProvider);
    final reads = <AsyncValue<Object?>>[bookings, levels];
    final sources = <ProviderOrFamily>[reservationsForDayProvider(day), levelsProvider];
    final plans = <FloorPlan>[];
    for (final level in levels.value ?? const <Level>[]) { // empty-ok: a failed read shows the banner below
      final plan = ref.watch(floorPlanProvider(level.id));
      reads.add(plan);
      sources.add(floorPlanProvider(level.id));
      if (plan.value case final p?) plans.add(p);
    }
    final failure = todayReadFailure(ref, reads, sources);
    final counts = placesInUseAt(plans, bookings.value ?? const <Reservation>[], now); // empty-ok: a failed read shows the banner
    return Card(
      key: const ValueKey('overview-today-places'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(l10n.overviewPlacesInUse, style: Theme.of(context).textTheme.titleSmall)),
                if (mayOpen(Routes.reserve, ref.watch(myPermissionsProvider)))
                  TextButton(
                    key: const ValueKey('overview-today-places-plan'),
                    onPressed: () => context.push(Routes.reserve),
                    child: Text(l10n.overviewPlacesPlan),
                  ),
              ],
            ),
            if (failure != null)
              failure
            else if (reads.any((r) => r.isLoading && !r.hasValue))
              const LinearProgressIndicator(key: ValueKey('overview-today-places-loading'))
            else if (counts.isEmpty)
              Text(l10n.overviewPlacesNone, key: const ValueKey('overview-today-places-none'))
            else
              for (final kind in ResourceKind.values)
                if (counts[kind] case final c?)
                  Padding(
                    key: ValueKey('overview-today-places-${kind.name}'),
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                    child: Text(l10n.overviewPlacesLine(_kindWords(l10n, kind), c.used, c.bookable)),
                  ),
          ],
        ),
      ),
    );
  }
}
