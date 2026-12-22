// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's guard of a floor the business rents itself, by the server's rules, order, code and words
// (reservation_rental_guard): such a floor is rented out room by room, a room only with an active lease, inside its first
// and last day, and never to a customer, for whom no room is opened.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../../features/money/domain/rented_floor_refusal.dart';
import '../../../features/money/domain/room_level_kind.dart';
import '../../../features/money/domain/room_rental.dart';
import '../../../features/money/domain/space_rental.dart';
import '../../codes/dk_code.dart';
import 'floor_plan_repository.dart';
import 'room_rental_repository.dart';

/// The refusal of [rule] in the server's shape: its code, its [words], and the rule with its [day] as details.
Never _refuse(RentedFloorRule rule, String words, {String? day}) => throw PostgrestException(
  message: words,
  code: DkCode.dkk48,
  details: jsonEncode({'reason': rule.wire, 'date': ?day}),
);

/// Refuses renting [place] of [plan] to a customer from [startsAt] to [endsAt] when it is on a floor the business rents
/// ([rooms]) and the lease does not allow it; the days are those of [location].
void refuseByLease(
  FakeRoomRentalRepository rooms,
  FakeFloorPlanRepository plan,
  RentalPlace place, {
  required DateTime startsAt,
  required DateTime endsAt,
  required tz.Location location,
}) {
  final desk = switch (place.kind) {
    RentalPlaceKind.seat => plan.seats.where((s) => s.id == place.id).firstOrNull?.deskId,
    RentalPlaceKind.desk => place.id,
    _ => null,
  };
  final office = place.kind == RentalPlaceKind.office
      ? place.id
      : plan.desks.where((d) => d.id == desk).firstOrNull?.officeId;
  final level = place.kind == RentalPlaceKind.level
      ? place.id
      : plan.offices.where((o) => o.id == office).firstOrNull?.levelId;
  final lease = rooms.rentals.where((r) => r.officeId == office).firstOrNull;
  final rentedFloor = rooms.levels.any((l) => l.id == level && l.kind == LevelKind.external);
  if (!rentedFloor && lease == null) return;

  if (place.kind == RentalPlaceKind.level) {
    _refuse(RentedFloorRule.wholeLevel, 'a rented room is booked room by room, not as a whole level');
  }
  if (lease == null || lease.status != RoomRentalStatus.active) {
    _refuse(RentedFloorRule.notLeased, 'that room is not rented');
  }
  // the last day is the one the last second falls on: an end at midnight belongs to the day before
  final first = isoDay(tz.TZDateTime.from(startsAt, location));
  final last = isoDay(tz.TZDateTime.from(endsAt.subtract(const Duration(seconds: 1)), location));
  final from = isoDay(lease.availableFrom);
  if (first.compareTo(from) < 0) {
    _refuse(RentedFloorRule.notYetAvailable, 'that room is available from $from', day: from);
  }
  if (lease.availableUntil case final end? when last.compareTo(isoDay(end)) > 0) {
    _refuse(RentedFloorRule.noLongerAvailable, 'that room is available until ${isoDay(end)}', day: isoDay(end));
  }
  _refuse(RentedFloorRule.notOpenToCustomer, 'that room is not open to you');
}
