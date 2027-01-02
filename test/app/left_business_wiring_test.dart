// SPDX-License-Identifier: AGPL-3.0-or-later
//
// After leaving a business the device keeps none of its pages: what goes, what stays, and what does not count as leaving.
import 'dart:async';

import 'package:deskilo/app/left_business_wiring.dart';
import 'package:deskilo/core/backend/operation_context.dart';
import 'package:deskilo/core/cache/cache_store.dart';
import 'package:deskilo/core/cache/target_cache_store.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/business_listing_seam.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_providers.dart';

const _hour = Duration(hours: 1);

/// Refuses to drop anything, as a device whose storage does not answer.
class _StuckStore extends InMemoryCacheStore {
  @override
  Future<void> invalidatePrefix(String prefix) async => throw StateError('no storage');
}

/// The copies filed under the business [id] of the server [network] for [account].
TargetCacheStore _filedUnder(CacheStore cache, String id, {String network = 'home', String account = 'user-1'}) => TargetCacheStore(
  cache,
  WorkspaceContext.namespaceOf(
    WorkspaceTarget.stored(networkId: '$network:$id', installationId: '', workspaceId: id),
    account,
  ),
);

void main() {
  final open = FakeWorkspaceRepository.withWorkspace().workspaces.single;
  Workspace business(String id, {String network = 'home'}) => open.copyWith(id: id, networkId: '$network:$id');

  /// The pages of a business as the app keeps them: its floors, a plan, its bookings and its settings.
  Future<void> keep(CacheStore cache, String id, {String network = 'home', String account = 'user-1'}) async {
    await cache.put('levels:$id', [
      {'id': 'floor-$id'},
    ], ttl: _hour);
    await cache.put('plan:floor-$id', const <Object?>[], ttl: _hour);
    await cache.put('resv:$id:a:b', const <Object?>[], ttl: _hour);
    await _filedUnder(cache, id, network: network, account: account).put('resv:$id:a:b', const <Object?>[], ttl: _hour);
  }

  /// Which of these pages are still there.
  Future<List<bool>> kept(CacheStore cache, String id, {String network = 'home', String account = 'user-1'}) async => [
    await cache.get('levels:$id') != null,
    await cache.get('plan:floor-$id') != null,
    await cache.get('resv:$id:a:b') != null,
    await _filedUnder(cache, id, network: network, account: account).get('resv:$id:a:b') != null,
  ];

  const all = [true, true, true, true], none = [false, false, false, false];

  ({ProviderContainer app, FakeWorkspaceRepository server, FakeAuthRepository auth}) start(CacheStore cache, List<String> ids) {
    final server = FakeWorkspaceRepository.withWorkspace();
    server.workspaces
      ..clear()
      ..addAll(ids.map(business));
    final auth = FakeAuthRepository.signedIn();
    final app = ProviderContainer(
      overrides: [
        leftBusinessFromApp,
        cacheStoreProvider.overrideWithValue(cache),
        authRepositoryProvider.overrideWithValue(auth),
        workspaceListRepositoryProvider.overrideWithValue(server),
      ],
      retry: (_, _) => null,
    );
    addTearDown(app.dispose);
    // the shell reads the list all the time, and with it who is signed in
    app.listen(myWorkspacesProvider, (_, _) {}, onError: (_, _) {});
    return (app: app, server: server, auth: auth);
  }

  /// Reads the list again and lets the work after it end.
  Future<void> again(ProviderContainer app) async {
    await app.read(authStateProvider.future);
    app.invalidate(myWorkspacesProvider);
    await app.read(myWorkspacesProvider.future);
    await pumpEventQueue();
  }

  test('the pages of the business that was left go, those of another stay', () async {
    final cache = InMemoryCacheStore();
    final (:app, :server, auth: _) = start(cache, ['ws-1', 'ws-2']);
    await again(app);
    await keep(cache, 'ws-1');
    await keep(cache, 'ws-2');
    await again(app);
    expect(await kept(cache, 'ws-1'), all, reason: 'still listed');

    server.workspaces.removeWhere((one) => one.id == 'ws-1');
    await again(app);
    expect(await kept(cache, 'ws-1'), none);
    expect(await kept(cache, 'ws-2'), all);
  });

  test('a membership ended while the app was closed is learned at the next start', () async {
    final cache = InMemoryCacheStore();
    await again(start(cache, ['ws-1', 'ws-2']).app);
    await keep(cache, 'ws-1');
    await keep(cache, 'ws-2');

    await again(start(cache, ['ws-2']).app);
    expect(await kept(cache, 'ws-1'), none);
    expect(await kept(cache, 'ws-2'), all);
  });

  test('the last business left leaves nothing either', () async {
    final cache = InMemoryCacheStore();
    final (:app, :server, auth: _) = start(cache, ['ws-1']);
    await again(app);
    await keep(cache, 'ws-1');
    server.workspaces.clear();
    await again(app);
    expect(await kept(cache, 'ws-1'), none);
  });

  test('a list that could not be read says nothing about leaving', () async {
    final cache = InMemoryCacheStore();
    final (:app, :server, auth: _) = start(cache, ['ws-1']);
    await again(app);
    await keep(cache, 'ws-1');
    server.fetchFailure = TimeoutException('offline');
    await expectLater(again(app), throwsA(isA<TimeoutException>()));
    await pumpEventQueue();
    expect(await kept(cache, 'ws-1'), all);

    server.fetchFailure = null;
    await again(app);
    expect(await kept(cache, 'ws-1'), all, reason: 'and the next answer lists it still');
  });

  test('an answer that comes back for somebody who is no longer signed in counts for nobody', () async {
    final cache = InMemoryCacheStore();
    final app = start(cache, ['ws-1']).app;
    await again(app);
    await keep(cache, 'ws-1');
    final listing = app.read(businessListingProvider)!;
    var account = 'user-1' as String?;
    final answered = listing('', () => account);
    account = null;
    answered(const []);
    listing('', () => null)(const []);
    await pumpEventQueue();
    expect(await kept(cache, 'ws-1'), all);
  });

  test('a business of the same id on another server keeps its pages', () async {
    final cache = InMemoryCacheStore();
    final (:app, :server, auth: _) = start(cache, ['ws-1']);
    final listing = app.read(businessListingProvider)!;
    await again(app);
    listing('https://other.example', () => 'local-7')([business('ws-1', network: 'other'), business('ws-9', network: 'other')]);
    await pumpEventQueue();
    await keep(cache, 'ws-1');
    await keep(cache, 'ws-1', network: 'other', account: 'local-7');
    await keep(cache, 'ws-9', network: 'other', account: 'local-7');

    server.workspaces.clear();
    await again(app);
    expect(await kept(cache, 'ws-1'), [true, true, true, false], reason: 'only what is filed under this server');
    expect(await kept(cache, 'ws-1', network: 'other', account: 'local-7'), all);

    listing('https://other.example', () => 'local-7')([business('ws-9', network: 'other')]);
    await pumpEventQueue();
    expect(await kept(cache, 'ws-1', network: 'other', account: 'local-7'), none, reason: 'left there as well');
    expect(await kept(cache, 'ws-9', network: 'other', account: 'local-7'), all);
  });

  test('what waits on the device to be sent is no page and stays', () async {
    final cache = InMemoryCacheStore();
    final (:app, :server, auth: _) = start(cache, ['ws-1']);
    await again(app);
    await cache.put('waiting:ws-1', 'a change', ttl: _hour);
    server.workspaces.clear();
    await again(app);
    expect(await cache.get('waiting:ws-1'), isNotNull);
  });

  test('a storage that does not answer never keeps the list from the person', () async {
    final cache = _StuckStore();
    final (:app, :server, auth: _) = start(cache, ['ws-1', 'ws-2']);
    await again(app);
    server.workspaces.removeWhere((one) => one.id == 'ws-1');
    await again(app);
    expect(app.read(myWorkspacesProvider).value!.map((one) => one.id), ['ws-2']);
  });
}
