// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which calls say the date in view: those made with a test business selected, never those with a real one.
import 'package:deskilo/core/backend/business_date_gate.dart';
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/backend/own_writes.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_clock.dart';
import 'package:deskilo/features/workspace/providers/workspace_clock_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/test_clock.dart';

const _real = Workspace(id: 'real', name: 'R', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: 'x', environment: 'prod');

/// A test business.
Workspace _test(String id) => _real.copyWith(id: id, environment: 'dev');

/// The clock a server tells for [id], or the failure to tell it.
class _Clocks implements WorkspaceClockRepository {
  final revisions = <String, int>{};
  final asked = <String>[];
  bool down = false;

  @override
  Future<WorkspaceClock> read(String id) async {
    asked.add(id);
    if (down) throw const PostgrestException(message: 'down', code: '57014');
    return WorkspaceClock(workspaceId: id, revision: revisions[id] ?? 0, timezone: 'Europe/Paris', now: kTestNow, realNow: kTestNow);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Workspace selected;
  late _Clocks clocks;
  late SupabaseClient client;
  late ProviderContainer container;
  setUp(() {
    selected = _real;
    clocks = _Clocks();
    client = SupabaseClient('https://host.example', 'key', authOptions: const AuthClientOptions(autoRefreshToken: false));
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        selectedWorkspaceClientProvider.overrideWithValue(client),
        workspaceClockRepositoryProvider.overrideWithValue(clocks),
        myWorkspacesProvider.overrideWith((ref) async => [_real, _test('a'), _test('b')]),
        currentWorkspaceProvider.overrideWith((ref) async => selected),
      ],
    );
    container.listen(clockHeaderProvider, (_, _) {});
    addTearDown(container.dispose);
    addTearDown(client.dispose);
  });

  /// What the calls say once [business] is selected and everything has been read.
  Future<String?> saidIn(Workspace business) async {
    selected = business;
    container.invalidate(currentWorkspaceProvider);
    await pumpEventQueue();
    container.read(clockHeaderProvider);
    return client.rest.headers[clockHeader];
  }

  test('a test business says its date, which changes with it and leaves with the business', () async {
    clocks.revisions['a'] = 3;
    expect(await saidIn(_test('a')), 'a:3');
    clocks.revisions['a'] = 4;
    container.invalidate(workspaceClockProvider('a'));
    expect(await saidIn(_test('a')), 'a:4');
    expect(await saidIn(_test('b')), isNull); // it never had a date
    expect(await saidIn(_real), isNull);
  });

  test('a real business says nothing and is not asked about', () async {
    expect(await saidIn(_real), isNull);
    expect(clocks.asked, isEmpty);
  });

  test('while the date cannot be read the calls say so, and the next answer sets them right', () async {
    clocks
      ..down = true
      ..revisions['a'] = 5;
    expect(await saidIn(_test('a')), BusinessDateGate.unknownHeader('a'));
    clocks.down = false;
    container.invalidate(workspaceClockProvider('a'));
    expect(await saidIn(_test('a')), 'a:5');
  });

  test('a write to a test business that is not selected says its own date, read when it is made, and again after a refusal', () async {
    final sent = <String?>[];
    final calls = OwnWritesClient(MockClient((request) async {
      sent.add(request.headers[clockHeader]);
      return http.Response('{}', sent.length == 1 ? 409 : 200);
    }));
    Future<void> book(String business) => calls.post(
      Uri.parse('https://host.example/rest/v1/rpc/book_session_once'), headers: {...client.rest.headers}, body: '{"p_workspace_id":"$business"}',
    );
    clocks.revisions
      ..['a'] = 3
      ..['b'] = 5;
    await saidIn(_test('a'));
    expect(clocks.asked, ['a']);
    await book('b');
    clocks.revisions['b'] = 6; // the owner had chosen another date meanwhile
    await book('b');
    await book('real');
    expect(sent, ['b:5', 'b:6', null]);
    container.dispose();
    expect(businessDateGate.hold('POST', Uri.parse('https://host.example/rest/v1/rpc/x'), {}, body: () => '{"p_workspace_id":"b"}'), isNull);
  });

  test('a test business on a linked server is asked about too', () async {
    clocks.revisions['far'] = 2;
    container.listen(selectedWorkspaceHostProvider, (_, _) {}); // the selection belongs to a session, which is read first
    await pumpEventQueue();
    container.read(selectedWorkspaceHostProvider.notifier).select('far', 'https://other.example');
    expect(await saidIn(_test('far')), 'far:2');
  });
}
