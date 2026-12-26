// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reserving a place for a project, composed where the app is assembled: the projects and the bookings do not import each
// other. The projects are told whether this person may book, and are given the way to the booking page, to a booking and to
// the bookings that belong to no project yet.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/realtime/saved_to.dart';
import '../../features/projects/providers/project_places.dart';
import '../../features/reservations/presentation/widgets/reference_open.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../projects_calendar.dart' show seesProjectBook;
import 'project_reserve_ask.dart';
import 'standing_bookings.dart';

/// Fills [projectPlacesProvider] in for the whole app.
final projectPlacesFromApp = projectPlacesProvider.overrideWithValue(
  const ProjectPlaces(
    offered: mayBookPlaces,
    reserve: _reserve,
    open: _open,
    standing: _standing,
    readAgain: _readAgain,
  ),
);

/// Whether the business books places and this person may: the rule of the booking page.
bool mayBookPlaces(WidgetRef ref) =>
    ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.placeBooking) &&
    ref.watch(myPermissionsProvider).contains(WorkspacePermission.makeReservations);

/// Opens the booking page for the project.
void _reserve(BuildContext context, {required String project, required DateTime day, required bool fromTime}) =>
    context.go(ProjectReserveAsk.fresh(project: project, fromTime: fromTime).addressOn(day));

/// Opens the sheet of a booking over the page, and reads the page again after it: the booking may have changed there.
void _open(BuildContext context, WidgetRef ref, String booking) => unawaited(() async {
  await openReservationById(context, ref, booking);
  if (context.mounted) await savedTo(ref, const ['project_entries', 'reservations']);
}());

AsyncValue<List<ProjectPlaceOffer>> _standing(WidgetRef ref, String workspace) =>
    ref.watch(standingBookingsProvider((workspace: workspace, book: seesProjectBook(ref))));

void _readAgain(WidgetRef ref) => ref.invalidate(standingBookingsProvider);
