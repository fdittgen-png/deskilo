// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which calls say the date in view: those made with a test business selected, never those with a real one.
import 'package:deskilo/core/backend/business_date_gate.dart';
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/backend/own_writes.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/workspace/application/system_date_commands.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_clock.dart';
import 'package:deskilo/features/workspace/providers/instance_providers.dart';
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

/// The person as a member of [id].
Member _me(String id, [MemberStatus status = MemberStatus.active]) =>
    Member(id: 'm-$id', workspaceId: id, userId: 'u', isAdmin: false, isOwner: false, status: status);

/// The clock a server tells for [id], or the failure to tell it.
class _Clocks implements WorkspaceClockRepository {
  final revisions = <String, int>{};
  final asked = <String>[];
  bool down = false;

  @override
  Future<WorkspaceClock> read(String id) async {
    asked.add(id);
    if (down) throw const PostgrestException(message: 'down', code: '57014');
    return WorkspaceClock(workspaceId: id, revision: revisions[id] ?? 0, timezone: 'Europe/Paris', now: kTestNow, realNow: kTestNow, chosenAt: chosen);
  }

  /// Three days wait after a choice; each day that runs is a change of the date, as on the server.
  int left = 0;
  void Function()? onDay;

  /// The date somebody chose, and what each choice of this device was sent with.
  DateTime? chosen;
  final sent = <int>[];
  void Function()? onChoice;

  /// Told when the days of a date are read.
  void Function()? onHistory;

  @override
  Future<ClockHistory> history(String id) async {
    onHistory?.call();
    return const ClockHistory();
  }

  Future<WorkspaceClock> _changed(String id) async {
    revisions[id] = (revisions[id] ?? 0) + 1;
    return WorkspaceClock(workspaceId: id, revision: revisions[id]!, timezone: 'Europe/Paris', now: kTestNow, realNow: kTestNow, daysLeft: left);
  }

  @override
  Future<WorkspaceClock> choose(String id, DateTime local, {required int revision, bool runs = false, ClockHour? hour}) async {
    sent.add(revision);
    onChoice?.call();
    if (revision != (revisions[id] ?? 0)) throw const PostgrestException(message: 'changed meanwhile', code: DkCode.dkt03);
    left = 3;
    return _changed(id);
  }

  @override
  Future<WorkspaceClock> runDay(String id) {
    onDay?.call();
    left--;
    return _changed(id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Workspace selected;
  late List<Member> mine;
  late bool operator;
  var stuckAsked = 0;
  late _Clocks clocks;
  late SupabaseClient client;
  late ProviderContainer container;
  setUp(() {
    selected = _real;
    operator = false;
    mine = [_me('a'), _me('b')];
    clocks = _Clocks();
    client = SupabaseClient('https://host.example', 'key', authOptions: const AuthClientOptions(autoRefreshToken: false));
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        selectedWorkspaceClientProvider.overrideWithValue(client),
        workspaceClockRepositoryProvider.overrideWithValue(clocks),
        myWorkspacesProvider.overrideWith((ref) async => [_real, _test('a'), _test('b')]),
        currentWorkspaceProvider.overrideWith((ref) async => selected),
        stuckBusinessesProvider.overrideWith((ref) {
          stuckAsked++;
          return const [];
        }),
        isPlatformOwnerProvider.overrideWith((ref) async => operator),
        myMembershipsProvider.overrideWith((ref) async => mine),
        myMemberProvider.overrideWith((ref) async {
          final open = await ref.watch(currentWorkspaceProvider.future);
          return mine.where((m) => m.workspaceId == open?.id).firstOrNull;
        }),
      ],
    )
      ..listen(clockHeaderProvider, (_, _) {})
      ..listen(selectedWorkspaceHostProvider, (_, _) {}); // a selection belongs to a session, which is read first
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

  test('the days are read with the date as it is after the change, not as it was before', () async {
    clocks.revisions['a'] = 3;
    await saidIn(_test('a'));
    final said = <String?>[];
    clocks.onHistory = () => said.add(client.rest.headers[clockHeader]);
    container.listen(clockHistoryProvider('a'), (_, _) {});
    await container.read(clockHistoryProvider('a').future);
    clocks.revisions['a'] = 4;
    container.invalidate(workspaceClockProvider('a'));
    await container.read(clockHistoryProvider('a').future);
    await pumpEventQueue();
    expect(said, ['a:3', 'a:4'], reason: 'the server refuses a call that says the date before the change');
  });

  test('each day of a longer jump is run with the date the day before left behind', () async {
    clocks.revisions['a'] = 1;
    expect(await saidIn(_test('a')), 'a:1');
    final said = <String?>[];
    clocks.onDay = () => said.add(client.rest.headers[clockHeader]);
    container.listen(systemDateCommandsProvider('a'), (_, _) {});
    await container.read(systemDateCommandsProvider('a').notifier).choose(DateTime(2027), revision: 1, runs: false);
    expect(said, ['a:2', 'a:3', 'a:4']);
  });

  test('the list of stuck businesses is read again when a day was run from its page', () async {
    clocks.revisions['a'] = 1;
    await saidIn(_test('a'));
    stuckAsked = 0;
    container.listen(stuckBusinessesProvider, (_, _) {});
    await container.read(stuckBusinessesProvider.future);
    expect(stuckAsked, 1);
    await container.read(systemDateCommandsProvider('a').notifier).choose(DateTime(2027), revision: 1, runs: false);
    await container.read(stuckBusinessesProvider.future);
    expect(stuckAsked, greaterThan(1), reason: 'the day may have gone through');
  });

  test('a day the server ran by itself since the page was read does not refuse the choice; a date somebody else chose does', () async {
    clocks
      ..revisions['a'] = 1
      ..chosen = kTestNow;
    await saidIn(_test('a'));
    final said = <String?>[], commands = container.read(systemDateCommandsProvider('a').notifier);
    clocks
      ..onChoice = (() => said.add(client.rest.headers[clockHeader]))
      ..revisions['a'] = 2;
    await commands.choose(kTestNow, revision: 1, runs: false);
    expect(clocks.sent, [1, 2]);
    expect(said, ['a:1', 'a:2'], reason: 'the header follows too');
    clocks
      ..chosen = kTestNow.add(const Duration(days: 1))
      ..revisions['a'] = 9;
    final known = container.read(workspaceClockProvider('a')).value!.clock.revision;
    await expectLater(commands.choose(kTestNow, revision: known, runs: false), throwsA(isA<PostgrestException>()));
    expect(clocks.sent.last, known, reason: 'it is not sent again over the date of somebody else');
  });

  test('the operator of the installation reads the date of a business that is not theirs, nobody else asks for it', () async {
    await saidIn(_real);
    expect(await container.read(workspaceClockProvider('stuck').future), isNull);
    expect(clocks.asked, isEmpty);
    operator = true;
    container.invalidate(isPlatformOwnerProvider);
    expect((await container.read(workspaceClockProvider('stuck').future))?.clock.workspaceId, 'stuck');
  });

  test('the clock is read again when choosing a date is switched on', () async {
    final all = [_test('a')];
    final own = ProviderContainer(retry: (_, _) => null, overrides: [
      selectedWorkspaceClientProvider.overrideWithValue(client),
      workspaceClockRepositoryProvider.overrideWithValue(clocks),
      myWorkspacesProvider.overrideWith((ref) async => [...all]),
      myMembershipsProvider.overrideWith((ref) async => mine),
      currentWorkspaceProvider.overrideWith((ref) async => null),
    ]);
    addTearDown(own.dispose);
    own.listen(workspaceClockProvider('a'), (_, _) {});
    await pumpEventQueue();
    expect(clocks.asked, ['a']);
    all[0] = _test('a').copyWith(featureFlags: {'systemDate': true});
    own.invalidate(myWorkspacesProvider);
    await pumpEventQueue();
    expect(clocks.asked, ['a', 'a']);
  });

  test('who waits to be let in is told no date and can still write; let in, they hear it', () async {
    clocks.revisions['a'] = 3;
    mine = []; // right after joining the business is there before the membership
    expect(await saidIn(_test('a')), isNull);
    mine = [_me('a', MemberStatus.pending)];
    container.invalidate(myMemberProvider);
    expect(await saidIn(_test('a')), isNull);
    expect(clocks.asked, isEmpty);
    final headers = <String, String>{}; // of their own write, which leaves and says no date
    await businessDateGate.hold('POST', Uri.parse('https://host.example/rest/v1/rpc/x'), headers, body: () => '{"p_workspace_id":"a"}');
    expect(headers, isEmpty);
    mine = [_me('a')];
    container.invalidate(myMemberProvider);
    expect(await saidIn(_test('a')), 'a:3');
    expect(clocks.asked, ['a']);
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
    await pumpEventQueue();
    container.read(selectedWorkspaceHostProvider.notifier).select('far', 'https://other.example');
    expect(await saidIn(_test('far')), 'far:2');
  });
}
