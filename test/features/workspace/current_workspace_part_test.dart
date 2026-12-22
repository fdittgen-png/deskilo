// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5430 -- how a provider follows the open business: by its id alone, by its
// whole row, or by what the row switches on. What must hold: a read nobody
// watches still answers, an edit of the row reads again only what lives on
// it, and the features tell their readers only of a real change.
import 'dart:async';

import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Workspace _business(String name) => Workspace(
  id: 'ws-1',
  name: name,
  countryCode: 'DE',
  currencyCode: 'EUR',
  timezone: 'Europe/Berlin',
  inviteCode: 'GOODCODE22',
);

void main() {
  test('a read nobody watches answers, though its provider is disposed before '
      'the business is read', () async {
    final row = Completer<Workspace?>();
    var letGo = false;
    final id = FutureProvider.autoDispose<String?>((ref) {
      ref.onDispose(() => letGo = true);
      return currentWorkspaceId(ref);
    });
    final container = ProviderContainer(
      overrides: [currentWorkspaceProvider.overrideWith((ref) => row.future)],
    );
    addTearDown(container.dispose);

    final answer = container.read(id.future);
    // A provider without a listener is let go in the next turns.
    for (var turn = 0; turn < 100 && !letGo; turn++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(letGo, isTrue, reason: 'still held, the read below would prove nothing');
    row.complete(_business('Studio'));

    expect(await answer.timeout(const Duration(seconds: 5)), 'ws-1');
  });

  test('a business that could not be read is told to whoever asks for it late, '
      'and is no error of its own before', () async {
    final asked = Completer<void>();
    final id = FutureProvider<String?>((ref) async {
      final answer = currentWorkspaceId(ref);
      await asked.future;
      return answer;
    });
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [currentWorkspaceProvider.overrideWith((ref) => Future<Workspace?>.error(StateError('offline')))],
    );
    addTearDown(container.dispose);
    container.listen(id, (_, _) {}, onError: (_, _) {});
    // The read fails while the provider still waits for something else.
    for (var turn = 0; turn < 20; turn++) {
      await Future<void>.delayed(Duration.zero);
    }

    asked.complete();
    await expectLater(container.read(id.future), throwsA(anything));
  });

  test('an edit of the row reads again what lives on the row, and not what '
      'needs only the id', () async {
    var business = _business('Studio');
    var byId = 0;
    var byRow = 0;
    final list = FutureProvider<String?>((ref) {
      byId++;
      return currentWorkspaceId(ref);
    });
    final rules = FutureProvider<String?>((ref) {
      byRow++;
      return currentWorkspaceRowId(ref);
    });
    final container = ProviderContainer(
      overrides: [currentWorkspaceProvider.overrideWith((ref) async => business)],
    );
    addTearDown(container.dispose);
    container
      ..listen(list, (_, _) {})
      ..listen(rules, (_, _) {});
    await container.read(list.future);
    await container.read(rules.future);
    expect((byId, byRow), (1, 1));

    business = _business('Studio Nord');
    container.invalidate(currentWorkspaceProvider);
    await container.read(currentWorkspaceProvider.future);
    await container.pump();
    expect(await container.read(list.future), 'ws-1');
    expect(await container.read(rules.future), 'ws-1');

    expect((byId, byRow), (1, 2));
  });

  test('the features tell their readers of a change, and not of an equal set '
      'computed anew', () async {
    var on = {WorkspaceFeature.calendarTab, WorkspaceFeature.moneyTab};
    final container = ProviderContainer(
      overrides: [enabledFeaturesProvider.overrideWith((ref) async => on)],
    );
    addTearDown(container.dispose);
    final told = <Set<WorkspaceFeature>>[];
    container.listen(enabledFeaturesSyncProvider, (_, next) => told.add(next));
    Future<void> read(Set<WorkspaceFeature> next) async {
      on = next;
      container.invalidate(enabledFeaturesProvider);
      await container.read(enabledFeaturesProvider.future);
      await container.pump();
    }

    await read({WorkspaceFeature.moneyTab});
    expect(told.last, {WorkspaceFeature.moneyTab});

    final before = told.length;
    await read({WorkspaceFeature.moneyTab});
    expect(told, hasLength(before));
  });
}
