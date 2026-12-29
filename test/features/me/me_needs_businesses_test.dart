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
import 'package:deskilo/features/me/presentation/me_needs_businesses.dart' show otherServersAddress;
import 'package:deskilo/features/me/providers/my_waiting_provider.dart' show myWaitingProvider;
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonShapeException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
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

/// A business in which only connections and orders with other servers wait, the orders on both sides.
BusinessWaiting _servers() => BusinessWaiting(
  workspaceId: 'ws-2',
  count: 6,
  since: kTestNow.subtract(const Duration(days: 1)),
  otherServers: [
    const OtherServersWaiting(part: OtherServersPart.agree, count: 1, side: OtherServersSide.seller, record: 'c-1'),
    const OtherServersWaiting(part: OtherServersPart.messages, count: 2, side: OtherServersSide.buyer),
    OtherServersWaiting(part: OtherServersPart.orders, count: 3, since: kTestNow.subtract(const Duration(days: 1))),
  ],
);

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

  testWidgets('each part of other servers has its line, in German at twice the text; it goes with the right', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('de')];
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final waiting = FakeMyWaiting([_servers()]);
    await _pump(tester, waiting, size: const Size(390, 5200));
    expect(find.textContaining('1 Verbindung mit einem anderen Server zustimmen'), findsOneWidget);
    expect(find.textContaining('2 Verbindungen mit anderen Servern prüfen'), findsOneWidget);
    expect(find.textContaining('3 Bestellungen mit anderen Servern beantworten oder prüfen · seit gestern'), findsOneWidget);
    for (final part in OtherServersPart.values) {
      final line = tester.getRect(_key('me-needs-business-${part.name}-ws-2'));
      expect(line.left >= 0 && line.right <= 390, isTrue, reason: '$part stands at $line');
    }
    expect(tester.takeException(), isNull);

    waiting.rows = const [BusinessWaiting(workspaceId: 'ws-2')];
    ProviderScope.containerOf(tester.element(find.byType(Navigator).first)).invalidate(myWaitingProvider);
    await tester.pumpAndSettle();
    expect(_key('me-needs-business-ws-2'), findsNothing, reason: 'the right is gone, and so is the count');
  });

  testWidgets('a part on both sides opens what needs the person there', (tester) async {
    final repo = _businesses();
    final router = await _pump(tester, FakeMyWaiting([_servers()]), workspace: repo);
    await tester.tap(_key('me-needs-business-orders-ws-2'));
    await tester.pumpAndSettle();
    expect((router.state.uri.path, repo.serverDefaultWorkspaceId), (Routes.attention, 'ws-2'));
  });

  test('a part of one side leads to its list, and to the record it is about', () {
    String? to(OtherServersPart part, OtherServersSide? side, [String? record]) =>
        otherServersAddress(OtherServersWaiting(part: part, count: 1, side: side, record: record));
    for (final part in [OtherServersPart.agree, OtherServersPart.messages]) {
      expect(to(part, OtherServersSide.seller), Routes.moneyCustomers);
      expect(to(part, OtherServersSide.seller, 'c-1'), Routes.moneyCustomer('c-1'));
      expect(to(part, OtherServersSide.buyer), '/money/suppliers');
      expect(to(part, OtherServersSide.buyer, 's-1'), '/money/suppliers/s-1');
    }
    expect(to(OtherServersPart.orders, OtherServersSide.seller), Routes.moneyOrders);
    expect(to(OtherServersPart.orders, OtherServersSide.seller, 'o-1'), Routes.moneyOrder('o-1'));
    expect(to(OtherServersPart.orders, OtherServersSide.buyer), '/money/purchase-orders');
    expect(to(OtherServersPart.orders, OtherServersSide.buyer, 'p-1'), Routes.purchaseOrder('p-1'));
    expect(to(OtherServersPart.orders, null), isNull);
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

    test('what waits of other servers keeps its one count and is told by its parts', () async {
      final row = (await reader(200, [
        {
          'workspace_id': 'ws-2',
          'failed': <String>[],
          'requests': {'count': 2, 'since': '2026-05-12T08:00:00Z'},
          'other_servers': {
            'count': 4,
            'since': '2026-05-08T08:00:00Z',
            'agree': {'count': 0},
            'messages': {'count': 1, 'since': '2026-05-08T08:00:00Z', 'side': 'buyer', 'record': 's-1'},
            'orders': {'count': 3, 'since': '2026-05-09T08:00:00Z', 'side': 'seller'},
          },
        },
      ]).read()).single;
      expect((row.count, row.since), (6, DateTime.utc(2026, 5, 8, 8)));
      expect((row.rest, row.restSince), (2, DateTime.utc(2026, 5, 12, 8)));
      expect([for (final p in row.otherServers) (p.part, p.count, p.side, p.record)], [
        (OtherServersPart.messages, 1, OtherServersSide.buyer, 's-1'),
        (OtherServersPart.orders, 3, OtherServersSide.seller, null),
      ]);
    });

    test('a server from before the parts gives the one count', () async {
      final row = (await reader(200, [
        {
          'workspace_id': 'ws-2',
          'failed': <String>[],
          'other_servers': {'count': 4, 'since': '2026-05-08T08:00:00Z'},
        },
      ]).read()).single;
      expect((row.rest, row.restSince, row.otherServers.length), (4, DateTime.utc(2026, 5, 8, 8), 0));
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
