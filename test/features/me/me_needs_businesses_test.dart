// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Needs you" on Me names the businesses in which something waits: how many things and since when, the real sides
// first and a test side last and named so, one that could not be read said beside the others. Open goes to that
// business's own list. It is read when Me opens and when the app comes back to the front. A person with one business
// and a server that cannot say it yet show Me as it was.
import 'dart:convert';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/me/data/supabase_my_waiting.dart';
import 'package:deskilo/features/me/domain/my_waiting.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonShapeException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_my_waiting.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/no_my_sessions.dart';
import 'me_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// Four businesses of one person: the open one, a second, a third, and the test side of the second.
FakeWorkspaceRepository _businesses() {
  final repo = twoSpaces();
  final second = repo.workspaces.removeLast();
  Workspace side(String id, String name, String environment, {String pair = ''}) => second.copyWith(
    id: id,
    name: name,
    environment: environment,
    pairId: pair,
    featureFlags: const {'decisionSurface': true},
  );
  repo.workspaces.addAll([
    side('ws-2-test', 'Agence Numa', 'dev', pair: 'numa'),
    side('ws-2', 'Agence Numa', 'prod', pair: 'numa'),
    side('ws-3', 'Milan', 'prod'),
  ]);
  final member = repo.extraMyMemberships.removeLast();
  repo.extraMyMemberships.addAll([
    for (final id in ['ws-2', 'ws-2-test', 'ws-3']) member.copyWith(id: 'member-$id', workspaceId: id),
  ]);
  return repo;
}

/// What the server says of them: two things in the second business since yesterday, one on its test side since May,
/// and a third business it could not read.
List<BusinessWaiting> _rows() => [
  BusinessWaiting(workspaceId: 'ws-2-test', count: 1, since: DateTime(2026, 5, 2, 9)),
  BusinessWaiting(workspaceId: 'ws-2', count: 2, since: kTestNow.subtract(const Duration(days: 1))),
  const BusinessWaiting(workspaceId: 'ws-3', partial: true),
];

Future<GoRouter> _pump(
  WidgetTester tester,
  FakeMyWaiting waiting, {
  FakeWorkspaceRepository? workspace,
  Size size = const Size(390, 2600),
}) async {
  final router = await pumpMeApp(
    tester,
    workspace: workspace ?? _businesses(),
    size: size,
    waiting: waiting,
    extraOverrides: <Override>[
      personalShellEnabledProvider.overrideWithValue(true),
      noMySessions,
    ],
  );
  await goTo(tester, router, '/me');
  return router;
}

void main() {
  for (final size in const [Size(390, 2600), Size(1440, 1600)]) {
    testWidgets('at ${size.width.toInt()}: the real side first, the test side last and named, the unread one said', (
      tester,
    ) async {
      final repo = _businesses();
      final router = await _pump(tester, FakeMyWaiting(_rows()), workspace: repo, size: size);
      expect(find.text('2 to decide · since yesterday'), findsOneWidget);
      expect(find.text('Test business · 1 to decide · since May 2, 2026'), findsOneWidget);
      double top(String key) => tester.getTopLeft(_key(key)).dy;
      expect(top('me-needs-business-ws-2'), lessThan(top('me-needs-business-ws-2-test')));
      expect(_key('me-needs-business-ws-3'), findsNothing, reason: 'no number where none is known');
      expect(find.text('Not everything that waits in Milan could be read.'), findsOneWidget);
      expect(_key('me-overview-attention-none'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(_key('me-needs-business-open-ws-2'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, Routes.attention);
      expect(repo.serverDefaultWorkspaceId, 'ws-2', reason: 'the real side, not its test side');
    });
  }

  testWidgets('the test side opens the test side', (tester) async {
    final repo = _businesses();
    final router = await _pump(tester, FakeMyWaiting(_rows()), workspace: repo);
    await tester.tap(_key('me-needs-business-ws-2-test'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, Routes.attention);
    expect(repo.serverDefaultWorkspaceId, 'ws-2-test');
  });

  testWidgets('a read that failed is said, and Try again reads it', (tester) async {
    final waiting = FakeMyWaiting(_rows())..failure = const PostgrestException(message: 'no', code: '57014');
    await _pump(tester, waiting);
    expect(find.text('What waits in your businesses could not be read.'), findsOneWidget);
    expect(_key('me-overview-attention-none'), findsNothing, reason: 'unknown is not nothing');
    waiting.failure = null;
    await tester.tap(
      find.descendant(of: _key('me-needs-businesses-unavailable'), matching: find.byType(TextButton)),
    );
    await tester.pumpAndSettle();
    expect(_key('me-needs-businesses-unavailable'), findsNothing);
    expect(_key('me-needs-business-ws-2'), findsOneWidget);
  });

  testWidgets('read when Me opens and when the app comes back to the front, on no timer', (tester) async {
    final waiting = FakeMyWaiting(_rows());
    final router = await _pump(tester, waiting);
    expect(waiting.reads, 1);
    await tester.pump(const Duration(hours: 1));
    expect(waiting.reads, 1, reason: 'no timer');

    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    waiting.rows = const [];
    for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(waiting.reads, 2);
    expect(_key('me-needs-business-ws-2'), findsNothing, reason: 'decided meanwhile');

    await goTo(tester, router, '/');
    await goTo(tester, router, '/me');
    expect(waiting.reads, 3, reason: 'Me opened again');
  });

  testWidgets('one business, both sides of it: no row and no word about it', (tester) async {
    final repo = _businesses();
    repo.workspaces.removeWhere((w) => w.pairId != 'numa');
    final waiting = FakeMyWaiting(_rows())..failure = const PostgrestException(message: 'no', code: '57014');
    await _pump(tester, waiting, workspace: repo);
    expect(_key('me-needs-business-ws-2'), findsNothing);
    expect(_key('me-needs-businesses-unavailable'), findsNothing);
  });

  group('the answer of the server', () {
    SupabaseMyWaiting reader(int status, Object? body) => SupabaseMyWaiting(
      SupabaseClient(
        'http://waiting.test',
        'anon',
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode(body),
            status,
            request: request,
            headers: {'content-type': 'application/json'},
          ),
        ),
      ),
    );

    test('adds the lists of a business up and keeps the oldest time', () async {
      final rows = await reader(200, [
        {
          'workspace_id': 'ws-2',
          'failed': ['links'],
          'requests': {'count': 2, 'since': '2026-05-12T08:00:00Z'},
          'joins': {'count': 1, 'since': '2026-05-10T08:00:00Z'},
          'invoices': {'count': 0},
        },
      ]).read();
      expect(rows.single.count, 3);
      expect(rows.single.since, DateTime.utc(2026, 5, 10, 8));
      expect(rows.single.partial, isTrue, reason: 'the links could not be read');
    });

    test('a server without the function says nothing; any other refusal is a failure', () async {
      expect(await reader(404, {'code': PgCode.pgrstFunctionNotFound, 'message': 'Could not find the function'}).read(), isEmpty);
      await expectLater(
        reader(403, {'code': PgCode.insufficientPrivilege, 'message': 'permission denied'}).read(),
        throwsA(isA<PostgrestException>()),
      );
      await expectLater(reader(200, {'x': 1}).read(), throwsA(isA<JsonShapeException>()));
    });
  });
}
