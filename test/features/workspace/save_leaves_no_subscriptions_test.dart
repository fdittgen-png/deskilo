// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A save of the business invalidates the workspace context, and everything
// built on the selected workspace's client rebuilds. Each rebuild must drop
// the subscriptions of the one before: a graph that grows save by save makes
// every later frame slower. This reads the subscription counts on the three
// providers at the root of that graph, through the standard test overrides.
// ignore_for_file: invalid_use_of_internal_member, implementation_imports
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/operation_context_providers.dart';
import 'package:flutter_riverpod/src/internals.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// How many subscriptions [provider] holds in [container]: those on it
/// (its dependents, paused ones included) and those it holds on others.
///
/// Riverpod has no public reading of these; the element is internal.
({int dependents, int paused, int subscriptions}) _countsOf(
  ProviderContainer container,
  $ProviderBaseImpl<Object?> provider,
) {
  final element = container.readProviderElement(provider);
  final dependents = element.dependents ?? const [];
  return (
    dependents: dependents.length,
    paused: dependents.where((s) => s.isPaused || !s.impl.active).length,
    subscriptions: element.subscriptions?.length ?? 0,
  );
}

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
      'client': _countsOf(container, selectedWorkspaceClientProvider),
      'context': _countsOf(container, workspaceContextProvider),
      'clients': _countsOf(container, contextClientsProvider),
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
}
