// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- what a write on a recurring expense refreshes besides its own reads: the decisions it raised (#1449), in
// one place for the creation form, the occurrence card and a declared payment.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../events/providers/event_providers.dart';

/// Refreshes the pending decisions after a schedule, an occurrence or a declared payment was written.
void refreshExpenseDecisions(WidgetRef ref) => ref.invalidate(eventsProvider);

/// Refreshes the bookings and the decisions after a package was bought: its half days raise what may be booked.
void refreshBookingsAfterPurchase(WidgetRef ref) => invalidateBookingData(ref);
