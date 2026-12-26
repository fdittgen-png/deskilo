// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bookings of the reader that stand from today on and belong to no project yet, for the projects to offer. Everything is
// read from what the server holds, so nothing is lost with a window or a device.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/time/business_calendar.dart';
import '../../core/time/clock.dart';
import '../../features/events/providers/waiting_bookings.dart';
import '../../features/projects/presentation/project_words.dart' show projectAt, projectToday;
import '../../features/projects/providers/member_time_providers.dart';
import '../../features/projects/providers/project_places.dart';
import '../../features/projects/providers/project_providers.dart';
import '../../features/reservations/domain/my_reservations.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/providers/reservation_providers.dart';

/// Which bookings are asked for: those in one workspace, for a reader who sees the [book] of all projects or only their own
/// work.
typedef StandingBookingsAsk = ({String workspace, bool book});

/// The standing bookings of the reader that no event names, in the order of their days. One that waits for a decision is
/// left out until it stands. As far ahead as the person's own list of bookings may be asked for.
final standingBookingsProvider = FutureProvider.autoDispose.family<List<ProjectPlaceOffer>, StandingBookingsAsk>((
  ref,
  ask,
) async {
  final calendar = ref.watch(businessCalendarProvider), now = ref.watch(clockProvider).now();
  final waiting = ref.watch(waitingBookingIdsProvider);
  final limits = ref.watch(myReservationsLimitsProvider.future), hosts = ref.watch(myReservationsSourcesProvider.future);
  final pages = ref.watch(myReservationsRepositoryProvider);
  final days = (await limits).maxDays;
  final from = projectAt(calendar, projectToday(calendar, now), 0, 0).toUtc(), to = from.add(Duration(days: days));
  final host = (await hosts).where((h) => h.workspaceIds.contains(ask.workspace)).firstOrNull;
  if (host == null) return const [];
  final own = <MyReservationItem>[];
  MyReservationsQuery? next = MyReservationsQuery(from: from, to: to, workspaceId: ask.workspace);
  while (next != null) {
    final page = await pages.page(host, next);
    own.addAll(page.items);
    final after = page.next;
    next = page.hasMore && after != null ? next.continuedAfter(after) : null;
  }
  if (own.isEmpty) return const [];
  final named = ask.book
      ? [
          for (final e in (await ref.watch(
            projectDatedWorkProvider((workspaceId: ask.workspace, from: from, to: to)).future,
          )).entries)
            ?e.booking?.id,
        ]
      : [for (final t in (await ref.watch(memberTimeProvider(ask.workspace).future)).tasks) ?t.booking?.id];
  return [
    for (final r in own)
      if (r.status != ReservationStatus.cancelled && r.status != ReservationStatus.released)
        if (!waiting.contains(r.id) && !named.contains(r.id))
          (booking: r.id, place: r.placeLabel, starts: r.startsAt, ends: r.endsAt),
  ];
}, name: 'standingBookingsProvider');
