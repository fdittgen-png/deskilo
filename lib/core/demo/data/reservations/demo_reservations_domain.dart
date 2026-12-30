// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the one door through which the Demo's reservations speak the features' domain: each file below is counted
// once by the Demo's import budget, however many of the reservation units use it. Domain files only.
export 'package:deskilo/features/plan/domain/half_day_windows.dart';
export 'package:deskilo/features/reservations/domain/booking_use.dart' show CountedBooking, HalfDayCount;
export 'package:deskilo/features/reservations/domain/reservation.dart';
export 'package:deskilo/features/reservations/domain/reservation_repository.dart';
export 'package:deskilo/features/workspace/domain/booking_granularity.dart';
export 'package:deskilo/features/workspace/domain/booking_policies.dart';
