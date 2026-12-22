// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A save of the business invalidates the workspace context, and everything
// built on the selected workspace's client rebuilds. Each rebuild must drop
// the subscriptions of the one before: a graph that grows save by save makes
// every later frame slower. This reads the subscription counts on the three
// providers at the root of that graph, through the standard test overrides.
import 'package:deskilo/core/backend/connection_outcome.dart';
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/session/session_source.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/operation_context_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/subscription_counts.dart';
import '../../helpers/test_workspace_context.dart';

void main() {
  // The bundled settings registry is read through the asset bundle.
  TestWidgetsFlutterBinding.ensureInitialized();

  test('twenty saves of the business leave the subscriptions on the '
      "selected workspace's client, its context and the context clients "
      'as they were after the first', () async {
    final container = ProviderContainer(overrides: standardTestOverrides());
    addTearDown(container.dispose);
    // An always-alive reader of the business, as a menu count is: the
    // attention list reads repositories built on the workspace's client.
    final attention = container.listen(attentionProvider, (_, _) {});
    addTearDown(attention.close);
    final kinds = container.listen(businessKindRepositoryProvider, (_, _) {});
    addTearDown(kinds.close);

    /// One save, as the availability page makes it: the context is read
    /// again, and the list rebuilds on it.
    Future<void> save() async {
      container.invalidate(workspaceContextProvider);
      await container.read(workspaceContextProvider.future);
      await container.read(attentionProvider.future);
      await Future<void>.delayed(Duration.zero);
    }

    Map<String, Object> counts() => {
      'client': subscriptionCountsOf(container, selectedWorkspaceClientProvider),
      'context': subscriptionCountsOf(container, workspaceContextProvider),
      'clients': subscriptionCountsOf(container, contextClientsProvider),
    };

    await save();
    final first = counts();
    for (var n = 2; n <= 20; n++) {
      await save();
      expect(counts(), first, reason: 'after save $n');
    }
    // The counts stay flat because the client holds a value, as in the app.
    expect(
      container.read(selectedWorkspaceClientProvider),
      isNotNull,
      reason: "the workspace's client holds a value, as in the app",
    );
  });

  test('twenty changes of a refused workspace leave the subscriptions as they '
      'were after the first', () async {
    const source = 'https://refused.example';
    final container = ProviderContainer(
      overrides: [
        testContextClients(),
        sessionStateProvider.overrideWith((ref) => Stream.value('person-1')),
        // The context of a connected workspace whose installation refuses
        // the account: it watches the clients, as the app's does.
        workspaceContextProvider.overrideWith((ref) async {
          ref.watch(contextClientsProvider);
          await Future<void>.delayed(Duration.zero);
          throw ConnectionFailure(source, ConnectionFailureReason.denied);
        }),
      ],
    );
    addTearDown(container.dispose);
    // A selection belongs to a signed-in person: the session is known first.
    container.listen(sessionStateProvider, (_, _) {});
    await container.read(sessionStateProvider.future);
    container
        .read(selectedWorkspaceHostProvider.notifier)
        .select('ws-1', source);
    container.listen(businessKindRepositoryProvider, (_, _) {}, onError: (_, _) {});

    /// One change: the context is asked for again and refused again.
    Future<void> change() async {
      container.invalidate(workspaceContextProvider);
      await expectLater(
        container.read(workspaceContextProvider.future),
        throwsA(isA<ConnectionFailure>()),
      );
      await Future<void>.delayed(Duration.zero);
    }

    Map<String, Object> counts() => {
      'client': subscriptionCountsOf(
        container,
        selectedWorkspaceClientProvider,
      ),
      'context': subscriptionCountsOf(container, workspaceContextProvider),
      'clients': subscriptionCountsOf(container, contextClientsProvider),
    };

    await change();
    final first = counts();
    for (var n = 2; n <= 20; n++) {
      await change();
      expect(counts(), first, reason: 'after change $n');
    }
    // Refused where it is used, with the installation's own reason.
    expect(
      () => container.read(selectedWorkspaceClientProvider).rest,
      throwsA(
        isA<ConnectionFailure>().having(
          (f) => f.reason,
          'reason',
          ConnectionFailureReason.denied,
        ),
      ),
    );
  });
}
