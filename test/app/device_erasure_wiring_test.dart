// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the device drops of one business: its timer under the server that holds it, and the copies filed under the business's
// own name, while those of another business stay.
import 'package:deskilo/app/device_erasure_wiring.dart';
import 'package:deskilo/app/time_drafts_wiring.dart';
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/backend/operation_context.dart';
import 'package:deskilo/core/cache/cache_store.dart';
import 'package:deskilo/core/cache/target_cache_store.dart';
import 'package:deskilo/core/demo/data/default_level_store.dart';
import 'package:deskilo/core/storage/device_store.dart';
import 'package:deskilo/core/storage/space_prefs_store.dart';
import 'package:deskilo/features/plan/providers/default_level_controller.dart';
import 'package:deskilo/features/profile/providers/erasure_beside_seam.dart';
import 'package:deskilo/features/projects/providers/time_draft_providers.dart';
import 'package:deskilo/features/reservations/providers/default_period_controller.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../helpers/mock_providers.dart';

/// The open business `ws-1` lives on a connected installation.
class _OtherHost extends SelectedWorkspaceHost {
  @override
  ({String workspaceId, String source})? build() => (workspaceId: 'ws-1', source: 'https://other.example');
}

/// The copies filed under the business [id] of the installation the person is signed in to.
TargetCacheStore _filedUnder(CacheStore cache, String id) => TargetCacheStore(
  cache,
  WorkspaceContext.namespaceOf(
    WorkspaceTarget.stored(networkId: 'home:$id', installationId: 'home', workspaceId: id),
    'ana',
  ),
);

void main() {
  test('the timer and the copies of the business go, those of another stay', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final home = SupabaseClient('https://home.example', 'sb_publishable_test');
    final other = SupabaseClient('https://other.example', 'sb_publishable_test');
    addTearDown(home.dispose);
    addTearDown(other.dispose);
    final cache = InMemoryCacheStore();
    final open = FakeWorkspaceRepository.withWorkspace().workspaces.single;
    final app = ProviderContainer(
      overrides: [
        timeDraftStoreFromApp,
        deviceErasureFromApp,
        cacheStoreProvider.overrideWithValue(cache),
        currentAccountIdProvider.overrideWithValue('ana'),
        selectedWorkspaceHostProvider.overrideWith(_OtherHost.new),
        selectedWorkspaceClientProvider.overrideWithValue(other),
        personalClientProvider.overrideWithValue(home),
        myWorkspacesProvider.overrideWith(
          (ref) async => [
            for (final id in ['ws-2', 'ws-3']) open.copyWith(id: id, networkId: 'home:$id'),
          ],
        ),
      ],
    );
    addTearDown(app.dispose);
    await app.read(myWorkspacesProvider.future);
    for (final id in ['ws-2', 'ws-3']) {
      await app.read(timeDraftStoreProvider(id)).write('timer');
      await _filedUnder(cache, id).put('resv:$id:a:b', const <Object?>[], ttl: const Duration(hours: 1));
    }
    const secrets = FlutterSecureStorage();
    expect(await secrets.read(key: 'time.drafts.home.example.ws-2.ana'), 'timer', reason: 'on the server that holds it');

    await app.read(erasureOnDeviceProvider('ws-2'))!();
    expect(await app.read(timeDraftStoreProvider('ws-2')).read(), isNull);
    expect(await app.read(timeDraftStoreProvider('ws-3')).read(), 'timer');
    expect(await _filedUnder(cache, 'ws-2').get('resv:ws-2:a:b'), isNull);
    expect(await _filedUnder(cache, 'ws-3').get('resv:ws-3:a:b'), isNotNull);
  });

  test('what the person chose for the business goes; a pair keeps its entry on Me while one side remains', () async {
    final levels = InMemoryDefaultLevelStore(), periods = InMemoryDefaultPeriodStore();
    final places = InMemorySpacePrefsStore()
      ..prefs = const SpacePrefs(
        order: ['space:ws-2', 'pair:p'],
        favorites: {'space:ws-2'},
        ratings: {'space:ws-2': 4, 'pair:p': 5},
        groups: [SpaceGroup('g', 'Paris')],
        groupOf: {'space:ws-2': 'g'},
        lastUsed: {'space:ws-2': 1, 'pair:p': 2},
      );
    final open = FakeWorkspaceRepository.withWorkspace().workspaces.single;
    final app = ProviderContainer(
      overrides: [
        deviceErasureFromApp,
        timeDraftStoreProvider.overrideWith((ref, workspace) => MemoryDeviceStore()),
        cacheStoreProvider.overrideWithValue(InMemoryCacheStore()),
        currentAccountIdProvider.overrideWithValue('ana'),
        defaultLevelStoreProvider.overrideWithValue(levels),
        defaultPeriodStoreProvider.overrideWithValue(periods),
        spacePrefsStoreProvider.overrideWithValue(places),
        myWorkspacesProvider.overrideWith(
          (ref) async => [
            open.copyWith(id: 'ws-2', networkId: 'home:ws-2', pairId: ''),
            for (final id in ['ws-3', 'ws-4']) open.copyWith(id: id, networkId: 'home:$id', pairId: 'p'),
          ],
        ),
      ],
    );
    addTearDown(app.dispose);
    await app.read(myWorkspacesProvider.future);
    for (final id in ['ws-2', 'ws-3', 'ws-4']) {
      await levels.write(id, 'level-$id');
      await periods.write(id, 'full_day');
    }

    await app.read(erasureOnDeviceProvider('ws-2'))!();
    expect(levels.values.keys, ['ws-3', 'ws-4']);
    expect(periods.values.keys, ['ws-3', 'ws-4']);
    expect(places.prefs.toJson(), const SpacePrefs(
      order: ['pair:p'],
      ratings: {'pair:p': 5},
      groups: [SpaceGroup('g', 'Paris')],
      lastUsed: {'pair:p': 2},
    ).toJson());

    await app.read(erasureOnDeviceProvider('ws-3'))!();
    expect(levels.values.keys, ['ws-4']);
    expect(places.prefs.order, ['pair:p'], reason: 'its other side is still theirs');
  });
}
