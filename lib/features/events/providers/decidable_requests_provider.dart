// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which requests the person signed in may decide now, for a screen that offers
// a decision next to what it shows.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'event_providers.dart';

export 'event_providers.dart' show eventsProvider;

/// The ids of the requests the person signed in may decide now. Empty while
/// they are read for the first time, and when they cannot be read: a decision
/// is offered only to somebody who is known to have it. While they are read
/// again the last answer stays, so a button does not come and go.
final decidableRequestIdsProvider = Provider.autoDispose<Set<String>>((ref) {
  final requests = ref.watch(myPendingEventsProvider);
  return {
    if (!requests.hasError) ...?requests.value?.map((event) => event.id),
  };
});
