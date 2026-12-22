// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A workspace whose installation refuses the person has a silent feed: no
// channel is asked for, nothing fails, and a client that works again gets a
// real feed.
import 'package:deskilo/core/backend/connection_outcome.dart';
import 'package:deskilo/core/backend/refused_client.dart';
import 'package:deskilo/core/realtime/realtime_providers.dart';
import 'package:deskilo/core/realtime/realtime_sync.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a refused client has a silent feed; a client that works has a real '
      'one', () async {
    final refused = RefusedClient(
      ConnectionFailure('https://w.example', ConnectionFailureReason.denied),
    );
    final container = ProviderContainer(
      overrides: [
        realtimeWorkspaceClientProvider.overrideWithValue(refused),
        realtimeWorkspaceIdProvider.overrideWith((ref) => 'ws-1'),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(realtimeSyncProvider), isA<SilentRealtimeSync>());
    // The invalidator the shell holds completes instead of failing.
    final feed = realtimeInvalidatorProvider(RealtimeTarget.workspace);
    container.listen(feed, (_, _) {});
    await container.read(feed.future);
    expect(container.read(feed).hasError, isFalse);

    final working = SupabaseClient(
      'https://w.example',
      'sb_publishable_test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(working.dispose);
    container.updateOverrides([
      realtimeWorkspaceClientProvider.overrideWithValue(working),
      realtimeWorkspaceIdProvider.overrideWith((ref) => null),
    ]);
    expect(container.read(realtimeSyncProvider), isA<SupabaseRealtimeSync>());
  });
}
