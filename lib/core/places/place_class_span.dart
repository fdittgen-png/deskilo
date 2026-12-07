// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 1b -- a class that occupies a room placed on the floor plan, as a booking sees it: the place (a seat, a
// desk, an office or a level), the span it occupies (its buffers included) and the class's name. Nothing about who
// takes part.
import 'package:meta/meta.dart';

/// The kind of place a class room is (1105's place_kind); [unknown] for a kind this app does not know.
enum PlaceKind {
  seat,
  desk,
  office,
  level,
  unknown;

  /// The kind [wire] names, or [unknown].
  static PlaceKind of(String wire) =>
      values.firstWhere((k) => k.name == wire, orElse: () => unknown);
}

@immutable
class PlaceClassSpan {
  const PlaceClassSpan({
    required this.placeKind,
    required this.placeId,
    required this.startsAt,
    required this.endsAt,
    required this.title,
  });

  final PlaceKind placeKind;
  final String placeId;
  final DateTime startsAt;
  final DateTime endsAt;

  /// The class's name ("Yoga").
  final String title;

  /// Whether the class holds its place at some moment of [from, to).
  bool overlaps(DateTime from, DateTime to) =>
      startsAt.isBefore(to) && endsAt.isAfter(from);
}

/// Reads the classes that occupy placed rooms in a window; none where nothing is wired (the tests, the Demo).
abstract interface class PlaceClassSpansReader {
  Future<List<PlaceClassSpan>> spans(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  });
}

/// The reader that reads nothing.
class NoPlaceClassSpans implements PlaceClassSpansReader {
  const NoPlaceClassSpans();

  @override
  Future<List<PlaceClassSpan>> spans(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async => const [];
}
