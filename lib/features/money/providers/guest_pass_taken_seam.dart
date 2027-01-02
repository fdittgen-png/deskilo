// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which places a guest pass cannot have. The money feature reads no bookings: the app puts the answer here from the
// floors and the bookings that the plan reads.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/guest_pass.dart';

/// The ids of the seats that are booked or closed during any stay of a pass at this time. Read once for a time, and again
/// when the server refused the sale; not with every booking made elsewhere, because a sale whose answer was lost would
/// then find its own place taken and could not be sent again.
final guestPassTakenSeatsProvider = FutureProvider.autoDispose.family<Set<String>, GuestPassTime>(
  (ref, time) => throw UnimplementedError('the app gives the places that are taken'),
  retry: (_, _) => null,
  name: 'guestPassTakenSeatsProvider',
);
