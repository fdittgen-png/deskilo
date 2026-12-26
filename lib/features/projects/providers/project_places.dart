// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reserving a place for a project, as the projects take it from the app: the projects do not import the bookings, so the app
// says whether this person may book, opens its own booking page and a booking, and tells which bookings belong to no
// project yet.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A project a place is reserved for or a booking is linked to: its days are `yyyy-mm-dd`, no last one for an open end.
typedef ProjectPlaceTarget = ({String id, String title, String starts, String? ends});

/// A standing booking of the reader that no event names: which one, the name of its place, and when it is.
typedef ProjectPlaceOffer = ({String booking, String place, DateTime starts, DateTime ends});

/// What the app does with places for the projects.
class ProjectPlaces {
  const ProjectPlaces({
    required this.offered,
    required this.reserve,
    required this.open,
    required this.standing,
    required this.readAgain,
  });

  /// Whether the business books places and this person may.
  final bool Function(WidgetRef ref) offered;

  /// Opens the booking page on [day] for the project; [fromTime] comes back to the page Time, else to the project.
  final void Function(BuildContext context, {required String project, required DateTime day, required bool fromTime})
  reserve;

  /// Opens the booking with the id [booking].
  final void Function(BuildContext context, WidgetRef ref, String booking) open;

  /// The bookings of the reader from today on that stand and that no event names, in the order of their days.
  final AsyncValue<List<ProjectPlaceOffer>> Function(WidgetRef ref, String workspace) standing;

  /// Reads those bookings again after a failed read.
  final void Function(WidgetRef ref) readAgain;
}

/// The [ProjectPlaces] of the app; null where nobody filled them in, and then no place is spoken of.
final projectPlacesProvider = Provider<ProjectPlaces?>((_) => null);
