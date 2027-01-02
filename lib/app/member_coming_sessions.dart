// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The coming classes and appointments on a person's page, from what the desk reads of a customer: the same read the
// customer's own pane shows. The server tells a person's bookings to whoever manages the services, and to themselves; for
// every other reader nothing is asked.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';

import '../core/navigation/routes.dart';
import '../core/state/settled_value.dart';
import '../core/time/clock.dart';
import '../features/members/providers/member_sessions_seam.dart';
import '../features/sessions/domain/session_roster.dart' show RosterPlaceState;
import '../features/sessions/presentation/session_customer_pane.dart' show deskCustomerBookingsProvider;
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart'
    show enabledFeaturesSyncProvider, myMemberProvider, myPermissionsProvider;

/// Fills the members' page with the classes and appointments still to come that the person holds a place in.
final Override memberComingSessionsFromApp = memberComingSessionsProvider.overrideWith((ref, key) {
  final held = ref.watch(myPermissionsProvider);
  final own = ref.watch(myMemberProvider).settled?.id == key.memberId;
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions) ||
      !own && !held.contains(WorkspacePermission.manageServices)) {
    return noComingSessions;
  }
  final now = ref.watch(clockProvider).now();
  final bookings = deskCustomerBookingsProvider(key);
  return (
    read: ref.watch(bookings).settledRead.whenData(
      (all) => [
        // they come the latest first
        for (final b in all.reversed)
          if (!b.startsAt.isBefore(now) && (b.state == RosterPlaceState.booked || b.state == RosterPlaceState.held))
            (
              id: b.id,
              startsAt: b.startsAt,
              service: b.service,
              open: b.sessionId.isEmpty || !held.contains(WorkspacePermission.viewRoster)
                  ? null
                  : (context) => context.push(Routes.sessionRosterOf(b.sessionId)),
            ),
      ],
    ),
    retry: () => ref.invalidate(bookings),
  );
});
