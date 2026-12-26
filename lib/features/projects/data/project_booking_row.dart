// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The booking on an entry, as the projects' door answers it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../domain/project_booking.dart';

/// The booking the entry [r] names; null for one without, and on a server of before, which knows none.
ProjectBooking? projectBookingOf(JsonReader r) => switch (r.objectOrNull('booking')) {
  final b? => ProjectBooking(
    state: ProjectBookingState.of(b.stringOrNull('state')),
    moved: b.raw('moved') == true,
    id: b.stringOrNull('id'),
  ),
  null => null,
};
