// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a lease meets the places: the calendar of a place from the lease, the lease on the page of a place, what spreads its rent, and the words for a
// floor that two leases would cover. Each only for whoever may see what it leads to.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';
import 'package:schedule_board_core/schedule_board_core.dart' show BoardPeriod, Day;

import '../core/codes/dk_code.dart';
import '../core/data/server_error.dart';
import '../core/l10n/context_l10n.dart';
import '../core/navigation/place_seams.dart';
import '../core/places/plan_places.dart';
import '../core/trace/trace_logger.dart';
import '../features/money/application/lease_place_refused.dart';
import '../features/money/presentation/widgets/premises_lease_places.dart' show leasePlaceRefusalText;
import '../features/money/providers/lease_rent_seam.dart';
import '../features/money/providers/place_calendar_seam.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/presentation/widgets/lease_rent_spread_line.dart';
import '../features/workspace/providers/cost_allocation_providers.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'calendar/calendar_address.dart';
import 'lease_of_place.dart';

/// Gives the lease its way to the calendar and the line of its rent, the page of a place its lease, and a refused move of a floor its words.
final List<Override> leasePlacesFromApp = [
  // the calendar has its places for everybody while places are booked
  placeCalendarOpenerProvider.overrideWith(
    (ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.placeBooking) ? _openCalendar : null,
  ),
  placeNoteProvider.overrideWith((ref) {
    final reads = ref.watch(myPermissionsProvider);
    final may = reads.contains(WorkspacePermission.viewFinances) || reads.contains(WorkspacePermission.manageLease);
    if (!may || !ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.premisesLease)) return null;
    return (place) => LeaseOfPlace(place: place);
  }),
  // the same rights and functions the server asks for
  leaseRentLineProvider.overrideWith((ref) {
    final may = ref.watch(myPermissionsProvider);
    final on = ref.watch(enabledFeaturesSyncProvider);
    if (!may.contains(WorkspacePermission.viewFinances) ||
        !may.contains(WorkspacePermission.viewAnalytics) ||
        !on.contains(WorkspaceFeature.premisesLease) ||
        !on.contains(WorkspaceFeature.purchaseAnalytics)) {
      return null;
    }
    return LeaseRentLine(
      line: (workspaceId, leaseId) => LeaseRentSpreadLine(workspaceId: workspaceId, leaseId: leaseId),
      readAgain: (workspaceId, leaseId) => ref.invalidate(leaseRentSpreadProvider(workspaceId, leaseId)),
    );
  }),
  floorMoveRefusalProvider.overrideWithValue(floorMoveRefusalText),
];

/// Closes the lease and opens the calendar on [place] and the week of [day].
void _openCalendar(BuildContext context, PlaceRef place, DateTime day) {
  final router = GoRouter.of(context);
  // closed before the page under them may go: only lists to read stand here, nothing typed is lost
  Navigator.of(context).popUntil((route) => route.settings is Page || route.isFirst);
  router.go(
    CalendarAddress(tab: CalendarTab.places, day: Day.fromDate(day), period: BoardPeriod.week, place: place).location,
  );
}

/// Why a floor stays where it is: with the names of the leases for whoever may read them, without them for anybody else.
@visibleForTesting
String? floorMoveRefusalText(BuildContext context, Object error) {
  final l10n = context.l10n;
  if (leasePlaceRefused(error) case final refused?) return l10n.siteMoveRefused(leasePlaceRefusalText(context, refused));
  return _coveredUnnamed(error) ? l10n.siteMoveRefused(l10n.siteMoveCovered) : null;
}

/// Whether [error] says that two leases would cover the floor, without naming them.
bool _coveredUnnamed(Object error) {
  final details = serverErrorDetails(error);
  if (serverErrorCode(error) != DkCode.dkg11 || details == null) return false;
  try {
    final r = JsonReader.of(jsonDecode(details), context: 'floor refusal');
    return r.stringOr('field') == 'site_id' && r.stringOr('reason') == 'covered';
  } on FormatException catch (e, st) {
    TraceLogger.instance.log(TraceLevel.debug, 'workspace', 'a refusal without a detail to read', error: e, stackTrace: st);
    return false;
  }
}
