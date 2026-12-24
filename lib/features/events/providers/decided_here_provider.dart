// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/event_decision.dart';
import '../domain/workspace_event.dart';

/// The lists that were on the page when the server answered a decision: they still show the request as undecided.
typedef ListsBefore = ({List<WorkspaceEvent>? events, Map<String, List<EventDecision>>? decisions});

/// The requests this person has decided, by event id, from the server's answer until both lists were read again.
///
/// A request leaves the pile when the server has taken the decision, not when the reads that follow are there. Nothing
/// is guessed about the request itself: it only stops being asked. Once new lists are there they alone decide, so a
/// request that comes back to this person is asked again.
class DecidedHere extends Notifier<Map<String, ListsBefore>> {
  @override
  Map<String, ListsBefore> build() => const {};

  /// Notes that the server has the decision on [eventId], while the pages still hold [events] and [decisions]. What was
  /// noted over lists that are gone goes, so no old list is kept.
  void add(String eventId, {List<WorkspaceEvent>? events, Map<String, List<EventDecision>>? decisions}) => state = {
    for (final MapEntry(key: id, value: before) in state.entries)
      if (identical(before.events, events) || identical(before.decisions, decisions)) id: before,
    eventId: (events: events, decisions: decisions),
  };

  /// Whether [eventId] is decided and [events] or [decisions] are still the lists from before that decision.
  bool holds(String eventId, List<WorkspaceEvent> events, Map<String, List<EventDecision>> decisions) =>
      switch (state[eventId]) {
        final before? => identical(before.events, events) || identical(before.decisions, decisions),
        null => false,
      };
}

/// See [DecidedHere].
final decidedHereProvider = NotifierProvider<DecidedHere, Map<String, ListsBefore>>(DecidedHere.new, name: 'decidedHereProvider');
