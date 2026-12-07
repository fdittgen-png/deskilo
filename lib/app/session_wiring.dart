// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- what the sessions feature reads from the rest of the app: the places a class room may be, the same list (each
// level, then its rooms, desks and seats, named by their path) a seat display chooses from.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/money/providers/till_providers.dart' show tillBoardPlacesProvider;
import '../features/sessions/providers/session_providers.dart' show sessionRoomPlacesProvider;

/// The places a class room may be, from the business's floor plan.
final Override sessionRoomPlacesFromApp =
    sessionRoomPlacesProvider.overrideWith((ref) => ref.watch(tillBoardPlacesProvider.future));
