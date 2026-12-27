// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of a place and the pages that move a floor say of the leases, without knowing them: the app gives both, for the
// person looking on. With nothing given nothing is said.
import 'package:flutter/widgets.dart' show BuildContext, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../places/plan_places.dart';

/// Builds what is said of a place on its page; null while there is nothing for this person.
final placeNoteProvider = Provider<Widget Function(PlaceRef place)?>((ref) => null);

/// Why a floor could not come to another site, in words, from the error of the server; null when that was not the reason.
final floorMoveRefusalProvider = Provider<String? Function(BuildContext context, Object error)>((ref) => (_, _) => null);
