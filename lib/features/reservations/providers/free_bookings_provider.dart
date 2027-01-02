// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The coming bookings of a member who has left, for whoever may cancel them.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/clock.dart' show clockProvider;
import '../../workspace/providers/workspace_providers.dart';
import '../application/free_bookings.dart';
import '../domain/reservation.dart';
import 'reservation_providers.dart';

/// The way bookings are freed in the business on screen.
final freeBookingsProvider = Provider<FreeBookings>(
  (ref) => FreeBookings(ref.watch(reservationRepositoryProvider)),
  name: 'freeBookingsProvider',
);

/// The coming bookings of the member with this id; none for whoever may not cancel the bookings of others.
final comingBookingsOfProvider = FutureProvider.autoDispose.family<List<Reservation>, String>((ref, memberId) async {
  final free = ref.watch(freeBookingsProvider);
  if (!ref.watch(actsForReservationsProvider)) return const [];
  final now = ref.read(clockProvider).now();
  final workspaceId = await currentWorkspaceId(ref);
  return workspaceId == null ? const [] : free.comingOf(workspaceId, memberId, now);
}, name: 'comingBookingsOfProvider');
