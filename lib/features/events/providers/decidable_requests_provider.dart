// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a screen of another area asks of the requests: which of them the person
// signed in may decide now, and which ways of paying were used so far.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/event_payload_from_json.dart';
import '../domain/workspace_event.dart';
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

/// The ways of the recorded payments this person can read, the newest first;
/// none while they are not read, which only changes what a form proposes.
final usedPaymentWaysProvider = Provider.autoDispose<List<String?>>((ref) => [
  for (final event in ref.watch(eventsProvider).value ?? const <WorkspaceEvent>[]) // empty-ok: only a proposal
    if (event.type == EventType.payment) event.paymentWay,
]);
