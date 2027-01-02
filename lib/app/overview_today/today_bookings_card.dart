// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- Today's bookings on the Overview: the rest of the day's
// reservations, each with its person, its place, its time and where it stands
// in words; "All" opens the calendar on today. Composed in lib/app beside the
// resource agenda, where the reservations, the plan's places and the member
// names are all at hand; the Overview reaches it through
// overviewTodayCardsProvider.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:go_router/go_router.dart';

import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/business_calendar.dart';
import '../../core/time/clock.dart';
import '../../features/events/providers/waiting_bookings.dart';
import '../../features/plan/domain/level.dart';
import '../../features/plan/providers/floor_plan_providers.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/presentation/widgets/booking_range_text.dart';
import '../../features/reservations/presentation/widgets/my_reservations_layout.dart' show myReservationStatusWords;
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../resource_agenda/resource_agenda_places.dart';
import '../route_access.dart' show mayOpen;
import 'today_read_failure.dart';

/// How many of the day's next bookings the card lists; "All" opens the rest.
const _shown = 5;

/// The rest of today's bookings of [workspaceId].
class TodayBookingsCard extends ConsumerWidget {
  const TodayBookingsCard({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final now = ref.watch(clockProvider).now();
    final calendar = ref.watch(businessCalendarProvider);
    final day = dayKeyOf(businessDayOf(calendar, now));
    final bookings = ref.watch(reservationsForDayProvider(day));
    final levels = ref.watch(levelsProvider);
    final names = ref.watch(memberNamesProvider);
    final reads = <AsyncValue<Object?>>[bookings, levels, names];
    final sources = <ProviderOrFamily>[reservationsForDayProvider(day), levelsProvider, memberNamesProvider];
    final places = ResourceAgendaPlaces();
    for (final level in levels.value ?? const <Level>[]) { // empty-ok: a failed read shows the banner below
      final plan = ref.watch(floorPlanProvider(level.id));
      reads.add(plan);
      sources.add(floorPlanProvider(level.id));
      places.addLevel(level, plan.value, now);
    }
    final failure = todayReadFailure(ref, reads, sources);
    final next = [
      for (final b in bookings.value ?? const <Reservation>[]) // empty-ok: a failed read shows the banner below
        if (b.held && b.endsAt.isAfter(now)) b,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final format = businessClockFormatOf(context);
    final who = names.value ?? const <String, String>{}; // empty-ok: a failed read shows the banner below
    return Card(
      key: const ValueKey('overview-today-bookings'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(l10n.overviewTodayBookings, style: Theme.of(context).textTheme.titleSmall)),
                if (mayOpen(Routes.calendar, ref.watch(myPermissionsProvider)))
                  TextButton(
                    key: const ValueKey('overview-today-bookings-all'),
                    onPressed: () => context.push('${Routes.calendar}?day=$day'),
                    child: Text(l10n.overviewTodayAll),
                  ),
              ],
            ),
            if (failure != null)
              failure
            else if (reads.any((r) => r.isLoading && !r.hasValue))
              const LinearProgressIndicator(key: ValueKey('overview-today-bookings-loading'))
            else if (next.isEmpty)
              Text(l10n.overviewTodayNoBookings, key: const ValueKey('overview-today-bookings-none'))
            else
              for (final b in next.take(_shown))
                ListTile(
                  key: ValueKey('overview-today-booking-${b.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(who[b.memberId] ?? l10n.overviewTodaySomeone),
                  subtitle: Text(
                    [
                      places.label(b.seatId ?? b.deskId ?? b.officeId ?? b.levelId ?? ''),
                      bookingRangeText(context, format, l10n, b.startsAt, b.endsAt),
                      if (!b.startsAt.isAfter(now)) l10n.overviewTodayOngoing,
                      myReservationStatusWords(l10n, b.status,
                          waiting: ref.watch(waitingBookingIdsProvider).contains(b.id)),
                    ].where((p) => p.trim().isNotEmpty).join(' · '),
                  ),
                  onTap: mayOpen(Routes.reservation(b.id), ref.watch(myPermissionsProvider))
                      ? () => context.push(Routes.reservation(b.id))
                      : null,
                ),
          ],
        ),
      ),
    );
  }
}
