// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page and the sheet of a place, and the pages that move a floor, say of the bookings, the classes, the goods, the
// tills, the leases and the costs, without knowing them: the app gives each, for the person looking on. With nothing given
// nothing is said and nothing is asked.
import 'package:flutter/material.dart' show BuildContext, IconData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../l10n/app_localizations.dart';
import '../places/plan_places.dart';

/// What a place may be used for, in the order it is said.
enum PlaceUseKind { booked, classes, rentedOut, goods, till, lease, costs }

/// Whether places have pages now: they stand with the booking of places. The ways to them ask here.
final placePagesProvider = Provider<bool>((ref) => false, name: 'placePagesProvider');

/// The present state of one use, in a few words, and the page behind it.
class PlaceUseSaid {
  const PlaceUseSaid({required this.text, required this.open});

  final String Function(BuildContext context) text;
  final void Function(BuildContext context, WidgetRef ref) open;
}

/// One use of a place, given only to whoever may open the page behind it.
class PlaceUse {
  const PlaceUse({required this.said, required this.again});

  /// The state of the use at a place, in it and around it; null while there is none.
  final ProviderListenable<AsyncValue<PlaceUseSaid?>> Function(PlaceRef place) said;

  /// Reads again what the state is made of.
  final void Function(WidgetRef ref) again;
}

/// A form that puts a place to one more use, opened with that place filled in.
class PlaceUseAdd {
  const PlaceUseAdd({required this.name, required this.icon, required this.label, required this.offers, required this.open});

  /// The name of its button, for the tests.
  final String name;
  final IconData icon;
  final String Function(AppLocalizations l10n) label;

  /// Whether the form can take [place].
  final bool Function(PlanPlace place) offers;

  /// Opens the form with the place, or the use that is there already where only one is possible.
  final Future<void> Function(BuildContext context, WidgetRef ref, PlanPlace place) open;
}

/// Something that takes place at a place: when, and what it is called for the person looking on.
class PlaceNext {
  const PlaceNext({required this.id, required this.startsAt, required this.title, required this.when, required this.at, this.open});

  final String id;
  final DateTime startsAt;
  final String Function(BuildContext context) title;
  final String Function(BuildContext context) when;

  /// The place it is at: the one asked for, one in it or one around it.
  final PlaceRef at;

  /// Opens it; null where there is no page for this person.
  final void Function(BuildContext context)? open;
}

/// Where the page of a place reads what comes next in it.
class PlaceNextSource {
  const PlaceNextSource({required this.name, required this.read, required this.again});

  /// The name of its line when it could not be read, for the tests.
  final String name;
  final ProviderListenable<AsyncValue<List<PlaceNext>>> Function(PlaceRef place) read;

  /// Reads again what it is made of.
  final void Function(WidgetRef ref) again;
}

/// The uses this person may read; what is missing is neither asked for nor named.
final placeUsesProvider = Provider<Map<PlaceUseKind, PlaceUse>>((ref) => const {});

/// The further uses this person may give a place.
final placeUseAddsProvider = Provider<List<PlaceUseAdd>>((ref) => const []);

/// What this person may read of what comes next in a place.
final placeNextSourcesProvider = Provider<List<PlaceNextSource>>((ref) => const []);

/// Whether the page of the figures of the sites is open to this person now; the page of a site leads there.
final siteFiguresWayProvider = Provider<bool>((ref) => false, name: 'siteFiguresWayProvider');

/// Why a floor could not come to another site, in words, from the error of the server; null when that was not the reason.
final floorMoveRefusalProvider = Provider<String? Function(BuildContext context, Object error)>((ref) => (_, _) => null);
