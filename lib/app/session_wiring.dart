// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- what the sessions feature reads from the rest of the app: the places a class room may be, the same list (each
// level, then its rooms, desks and seats, named by their path) a seat display chooses from.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/money/providers/till_providers.dart' show tillBoardPlacesProvider;
import '../features/reservations/data/supabase_place_class_spans.dart';
import '../features/reservations/providers/reservation_providers.dart' show placeClassSpansReaderProvider;
import '../features/sessions/providers/session_providers.dart' show sessionRoomPlacesProvider;
import '../features/workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;

/// The places a class room may be, from the business's floor plan.
final Override sessionRoomPlacesFromApp =
    sessionRoomPlacesProvider.overrideWith((ref) => ref.watch(tillBoardPlacesProvider.future));

/// #4690 1b -- the classes that hold placed rooms, read from the business's server.
final Override placeClassSpansFromApp = placeClassSpansReaderProvider.overrideWith(
  (ref) => SupabasePlaceClassSpans(ref.watch(selectedWorkspaceClientProvider)),
);
