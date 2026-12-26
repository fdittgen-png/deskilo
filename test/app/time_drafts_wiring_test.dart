// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whose timer the device shows: the one of the account that is signed in. Signing out keeps it, another account finds none,
// and a draft whose time the server has goes with the next read of the person's time.
import 'package:deskilo/app/time_drafts_wiring.dart';
import 'package:deskilo/features/projects/application/time_draft_keeper.dart';
import 'package:deskilo/features/projects/domain/member_time.dart';
import 'package:deskilo/features/projects/domain/time_draft.dart';
import 'package:deskilo/features/projects/providers/member_time_providers.dart';
import 'package:deskilo/features/projects/providers/time_draft_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

final _nine = DateTime.utc(2026, 12, 28, 9), _ten = DateTime.utc(2026, 12, 28, 10);

/// Who is signed in, and what the server says of their time.
final _account = Provider<String?>((ref) => 'ana');
MemberTimeBook _book = const MemberTimeBook();

/// The app of [account] on this device.
ProviderContainer _app(SupabaseClient client, String? account) {
  final app = ProviderContainer(
    overrides: [
      timeDraftStoreFromApp,
      _account.overrideWithValue(account),
      currentAccountIdProvider.overrideWith((ref) => ref.watch(_account)),
      selectedWorkspaceClientProvider.overrideWithValue(client),
      memberTimeProvider.overrideWith((ref, workspace) async => _book),
    ],
  );
  addTearDown(app.dispose);
  app.listen(timeDraftsProvider('w1'), (_, _) {}, onError: (_, _) {});
  return app;
}

/// Signs [account] in to [app], on the same page.
void _signIn(ProviderContainer app, SupabaseClient client, String? account) => app.updateOverrides([
  timeDraftStoreFromApp,
  _account.overrideWithValue(account),
  currentAccountIdProvider.overrideWith((ref) => ref.watch(_account)),
  selectedWorkspaceClientProvider.overrideWithValue(client),
  memberTimeProvider.overrideWith((ref, workspace) async => _book),
]);

void main() {
  late SupabaseClient client;
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues({});
    _book = const MemberTimeBook();
    client = SupabaseClient('https://one.example', 'sb_publishable_test');
    addTearDown(client.dispose);
  });

  /// What [app] shows of the timer.
  Future<TimeDrafts> shown(ProviderContainer app) async => (await app.read(timeDraftsProvider('w1').future)).drafts;

  test('signing out keeps the timer; another account finds nothing, the first finds it again', () async {
    final app = _app(client, 'ana');
    await app.read(timeDraftsProvider('w1').notifier).change((d) => d.start('a', _nine, label: 'Sketch'));
    expect((await shown(app)).running!.label, 'Sketch');

    for (final other in [null, 'ben']) {
      _signIn(app, client, other);
      await app.pump();
      expect((await shown(app)).running, isNull, reason: 'signed in: $other');
    }
    _signIn(app, client, 'ana');
    await app.pump();
    expect((await shown(app)).running!.label, 'Sketch');
    expect((await shown(_app(client, 'ana'))).running!.id, 'a', reason: 'and so does the app when it is opened again');
  });

  test('a draft whose time the server has goes with the next read of the time', () async {
    final app = _app(client, 'ana');
    await app.read(timeDraftsProvider('w1').notifier).change((d) => d.start('a', _nine).start('b', _ten).stop(_ten));
    expect((await shown(app)).unsaved.map((d) => d.id), ['b', 'a']);

    _book = const MemberTimeBook(
      times: [
        MemberTime(
          id: 'a',
          project: 'p1',
          day: '2026-12-28',
          minutes: 60,
          label: 'Sketch',
          state: MemberTimeState.awaiting,
        ),
      ],
    );
    app.invalidate(memberTimeProvider('w1'));
    await app.read(memberTimeProvider('w1').future);
    await pumpEventQueue();
    expect((await shown(app)).unsaved.map((d) => d.id), ['b']);
    expect((await shown(_app(client, 'ana'))).unsaved.map((d) => d.id), ['b']);
  });

  test('what the device cannot read is said and stands until the person begins again', () async {
    FlutterSecureStorage.setMockInitialValues({'time.drafts.one.example.w1.ana': 'not ours'});
    final app = _app(client, 'ana');
    final said = await shown(app).then<Object>((d) => d, onError: (Object e) => e);
    expect(said, isA<TimeDraftsUnreadable>());
    await app.read(timeDraftsProvider('w1').notifier).beginAgain(said as TimeDraftsUnreadable);
    expect((await shown(app)).running, isNull);
  });
}
