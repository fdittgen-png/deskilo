// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which bookings wait for a decision: what the calendar, the lists and a booking's sheet say of them.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/validation_policy.dart';
import '../domain/workspace_event.dart';
import 'event_providers.dart';

export '../domain/workspace_event.dart' show EventStatus, EventType, WorkspaceEvent;

/// The ids of the bookings with a decision pending on them, as far as the reader's own feed names them. A request to
/// delete a booking is not among them: it leaves the booking as it is.
final waitingBookingIdsProvider = Provider<Set<String>>(
  (ref) => {
    for (final event in ref.watch(eventsProvider).value ?? const <WorkspaceEvent>[]) // empty-ok: no feed names no booking
      if (event.status == EventStatus.pending) ?event.reservationId,
  },
);

/// Whether the business decides about each booking of a whole desk, office or level.
final spacesNeedApprovalProvider = Provider<bool>(
  (ref) => (ref.watch(validationPoliciesProvider).value ?? const <ValidationPolicy>[]) // empty-ok: no rule asks nobody
      .any((p) => p.eventType == EventType.spaceReservation.dbName),
);
