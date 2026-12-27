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
import 'package:deskilo/features/profile/providers/erasure_beside_seam.dart';
import 'package:deskilo/features/projects/providers/time_draft_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
