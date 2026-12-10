// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 -- a person with no sessions on any host: what Me reads beside the place bookings in a test about the places.
import 'package:deskilo/features/sessions/data/in_memory_my_sessions.dart';
import 'package:deskilo/features/sessions/providers/my_sessions_providers.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

final Override noMySessions =
    mySessionsRepositoryProvider.overrideWithValue(InMemoryMySessions(items: () => const [], zoneOf: (_) => null));
