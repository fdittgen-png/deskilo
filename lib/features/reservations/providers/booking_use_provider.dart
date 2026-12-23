// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads what a booking not made yet would use: the person's month, their other bookings of the day, and their carnets.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/workspace_time.dart';
import '../../../core/trace/guarded.dart';
import '../../money/providers/credit_providers.dart';
import '../../money/providers/money_providers.dart';
import '../../plan/domain/seat.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/booking_use.dart';
import '../domain/reservation.dart';
import 'reservation_providers.dart';

/// The bookings asked about: whose they are, the seat or room ([seatId], null for a whole space), and their times.
@immutable
class BookingUseAsk {
  const BookingUseAsk({required this.memberId, required this.seatId, required this.windows});

  final String memberId;
  final String? seatId;
  final List<({DateTime start, DateTime end})> windows;

  @override
  bool operator ==(Object other) =>
      other is BookingUseAsk &&
      other.memberId == memberId &&
      other.seatId == seatId &&
      listEquals(other.windows, windows);

  @override
  int get hashCode => Object.hash(memberId, seatId, Object.hashAll(windows));
}

/// The bookings that count, as the statement scans them.
const _held = {ReservationStatus.reserved, ReservationStatus.checkedIn, ReservationStatus.completed};

/// What the carnets of a member hold at an instant; null when they may not or cannot be read.
final _carnetLeftProvider = FutureProvider.autoDispose.family<int?, ({String memberId, DateTime at})>(
  (ref, ask) => guardRead<int?>(
    domain: 'reservations',
    message: 'the carnets of the person booked could not be read',
    read: () => ref.watch(creditRepositoryProvider).memberCreditBalance(ask.memberId, at: ask.at),
    fallback: (_) => null,
  ),
  retry: (_, _) => null,
);

/// How the business counts half-days; null until its rules are read.
final _halfDayCountProvider = Provider.autoDispose<HalfDayCount?>((ref) {
  final granularity = ref.watch(bookingGranularityProvider).value;
  final hours = ref.watch(workHoursProvider).value;
  final policies = ref.watch(bookingPoliciesProvider).value;
  if (granularity == null || hours == null || policies == null) return null;
  return HalfDayCount(granularity: granularity, hours: hours, outside: policies.outsideHoursMode);
});

/// What the bookings of the ask use, month by month in time order; null when there is nothing to say: a place that uses
/// no half-days, an owner without a plan (they book freely), or anything the count needs that is not read.
final bookingUseProvider = Provider.autoDispose.family<List<BookingUse>?, BookingUseAsk>((ref, ask) {
  final count = ref.watch(_halfDayCountProvider);
  final seats = ref.watch(periodPlaceSeatsProvider).value;
  final members = ref.watch(workspaceMembersProvider).value;
  final me = ref.watch(myMemberProvider).value;
  if (count == null || seats == null) return null;
  final member = me?.id == ask.memberId ? me : members?.where((m) => m.id == ask.memberId).firstOrNull;
  if (member == null) return null;
  if (ask.seatId case final id? when seats[id]?.resourceKind != ResourceKind.seat) return null;
  bool usesHalfDays(String? seatId) =>
      seatId == null || (seats[seatId]?.resourceKind ?? ResourceKind.seat) == ResourceKind.seat;

  final byMonth = <String, List<({DateTime start, DateTime end})>>{};
  for (final window in [...ask.windows]..sort((a, b) => a.start.compareTo(b.start))) {
    (byMonth[monthKeyOf(WorkspaceTime.dateOf(window.start))] ??= []).add(window);
  }
  // Under the one catalogue a pass that is no carnet covers a half-day too, and no read says how many are left: then
  // nothing is claimed about carnets or a refusal.
  final onlyCarnets = !ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.useCatalogue);
  final uses = <BookingUse>[];
  var spent = 0;
  for (final MapEntry(key: period, value: windows) in byMonth.entries) {
    final month = ref.watch(memberStatementProvider(ask.memberId, period)).value;
    final reservations = ref.watch(reservationsForMonthProvider(period)).value;
    if (month == null || reservations == null) return null;
    if (!month.hasPlan && (member.isOwner || member.coOwner == CoOwnerStatus.active)) return null;
    final held = <CountedBooking>[
      for (final r in reservations)
        if (r.memberId == ask.memberId && _held.contains(r.status))
          (start: r.startsAt, end: r.endsAt, usesHalfDays: usesHalfDays(r.seatId)),
    ];
    var added = 0;
    for (final window in windows) {
      final booking = (start: window.start, end: window.end, usesHalfDays: true);
      added += count.added(booking, held);
      held.add(booking);
    }
    final first = ref.watch(_carnetLeftProvider((memberId: ask.memberId, at: windows.first.start)));
    final last = ref.watch(_carnetLeftProvider((memberId: ask.memberId, at: windows.last.start)));
    if (first.isLoading || last.isLoading) return null;
    // A carnet that ends between two dates of the month holds no one figure for both: then none is said.
    final left = onlyCarnets && first.value == last.value ? first.value : null;
    final use = BookingUse.of(month, added: added, carnetLeft: left == null ? null : math.max(0, left - spent));
    spent += use.carnet?.count ?? 0;
    uses.add(use);
  }
  return uses;
});
