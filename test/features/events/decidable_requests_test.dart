// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A decision is offered only to somebody who is known to have it: not while
// the requests are read, and not when they cannot be read.
import 'dart:async';

import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/decidable_requests_provider.dart';
import 'package:deskilo/features/events/providers/event_providers.dart' show myPendingEventsProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _request = WorkspaceEvent(
  id: 'e1',
  workspaceId: 'ws-1',
  type: EventType.payment,
  action: EventAction.created,
  actorMemberId: 'member-1',
  subjectMemberId: 'member-1',
  payload: const {},
  status: EventStatus.pending,
  createdAt: DateTime(2026, 11, 3),
);

void main() {
  test('nothing is decidable until the requests are read, nor once a later read fails', () async {
    var answer = Completer<List<WorkspaceEvent>>();
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [myPendingEventsProvider.overrideWith((ref) => answer.future)],
    );
    addTearDown(container.dispose);
    container.listen(decidableRequestIdsProvider, (_, _) {});
    expect(container.read(decidableRequestIdsProvider), isEmpty);

    answer.complete([_request]);
    await container.read(myPendingEventsProvider.future);
    expect(container.read(decidableRequestIdsProvider), {'e1'});

    // Read again: the last answer stays until the new one is there, and a failure takes it away.
    answer = Completer();
    container.invalidate(myPendingEventsProvider);
    expect(container.read(decidableRequestIdsProvider), {'e1'});
    answer.completeError(StateError('the requests could not be read'));
    await expectLater(container.read(myPendingEventsProvider.future), throwsStateError);
    expect(container.read(decidableRequestIdsProvider), isEmpty);
  });
}
