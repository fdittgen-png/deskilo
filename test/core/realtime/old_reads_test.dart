// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5851 -- a list no live feed reports on is read again when somebody turns to its page and it is older than the break
// after which the app reads everything again. The old rows stay until the new ones are there; a list that is young, or
// whose page is not on the screen, costs nothing; under an open form and without a connection everything stays as it is.
import 'dart:async';

import 'package:deskilo/core/backend/server_reach.dart';
import 'package:deskilo/core/realtime/old_reads.dart';
import 'package:deskilo/core/settings/setting_defaults.g.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/app_durations.dart';
import 'package:deskilo/core/ui/open_modal.dart';
import 'package:deskilo/core/ui/unsaved_changes_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Clock implements Clock {
  DateTime instant = DateTime.utc(2026, 12, 31, 9);
  @override
  DateTime now() => instant;
}

/// The server: how often each list was read, and what it answers now.
class _Server {
  final read = <String, int>{};
  String rows = 'old';
  Completer<void>? hold;

  Future<String> list(String name) async {
    read.update(name, (n) => n + 1, ifAbsent: () => 1);
    final answer = '$name: $rows';
    await hold?.future;
    return answer;
  }
}

late _Server _server;
final _orders = FutureProvider.autoDispose.family<String, String>((ref, id) => _server.list('orders'), name: 'orders');
final _bank = FutureProvider.autoDispose<String>((ref) => _server.list('bank'), name: 'bank');
final _matches = FutureProvider<String>((ref) => _server.list('matches'), name: 'matches');
final _bookings = FutureProvider.autoDispose<String>((ref) => _server.list('bookings'), name: 'bookings');

class _Page extends ConsumerWidget {
  const _Page(this.list);
  final FutureProvider<String> list;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      Scaffold(body: ref.watch(list).when(data: Text.new, error: (e, _) => Text('$e'), loading: () => const Text('loading')));
}

final _router = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/orders',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => shell,
        branches: [
          for (final (path, list) in [('/orders', _orders('ws')), ('/bank', _bank), ('/bookings', _bookings)])
            StatefulShellBranch(
              routes: [GoRoute(path: path, builder: (_, _) => _Page(list))],
            ),
        ],
      ),
      GoRoute(path: '/order', builder: (_, _) => const Scaffold(body: Text('one order'))),
    ],
  );
  router.routerDelegate.addListener(ref.read(oldReadsProvider).pageShown);
  ref.onDispose(router.dispose);
  return router;
});

void main() {
  late _Clock clock;
  late ServerReach reach;
  late GoRouter router;
  late ProviderContainer container;

  setUp(() {
    clock = _Clock();
    reach = ServerReach();
    _server = _Server();
  });

  Future<void> open(WidgetTester tester) async {
    final ages = ReadAges(clock: clock, reads: {_orders, _bank, _matches}, steady: {_matches});
    await tester.pumpWidget(
      ProviderScope(
        observers: [ages],
        overrides: [readAgesProvider.overrideWithValue(ages), serverReachProvider.overrideWithValue(reach)],
        child: Consumer(builder: (_, ref, _) => MaterialApp.router(routerConfig: router = ref.watch(_router))),
      ),
    );
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  }

  /// The moment after which old lists are read again, and the frame that shows them.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(AppDurations.pageSettled + const Duration(milliseconds: 10));
    await tester.pump();
    await tester.pump();
  }

  Future<void> goTo(WidgetTester tester, String path) async {
    router.go(path);
    await tester.pump();
    await settle(tester);
  }

  const threshold = Duration(minutes: SettingDefaults.presenceResyncAfterAwayMinutes);

  testWidgets('shown again after the break, it is read again with the old rows on the page until the new ones are there', (
    tester,
  ) async {
    await open(tester);
    await goTo(tester, '/bank');
    clock.instant = clock.instant.add(threshold);
    final answer = _server.hold = Completer<void>();
    _server.rows = 'new';

    await goTo(tester, '/orders');
    expect(_server.read['orders'], 2);
    expect(find.text('orders: old'), findsOneWidget);
    answer.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('orders: new'), findsOneWidget);
    expect(_server.read, {'orders': 2, 'bank': 1}, reason: 'the page that was left is read when it is opened');

    await goTo(tester, '/bank');
    expect(_server.read, {'orders': 2, 'bank': 2});
  });

  testWidgets('shown again before that, nothing is read', (tester) async {
    await open(tester);
    await goTo(tester, '/bank');
    clock.instant = clock.instant.add(threshold - const Duration(seconds: 1));
    await goTo(tester, '/orders');
    expect(_server.read, {'orders': 1, 'bank': 1});
  });

  testWidgets('back from a record that lay over the list, the list is read again', (tester) async {
    await open(tester);
    unawaited(router.push('/order'));
    await tester.pumpAndSettle();
    clock.instant = clock.instant.add(threshold);
    _server.rows = 'new';
    router.pop();
    await tester.pumpAndSettle(AppDurations.pageSettled);
    expect(find.text('orders: new'), findsOneWidget);
    expect(_server.read, {'orders': 2});
  });

  testWidgets('a page opened for the first time reads once, and a list the live feed reports on is left alone', (tester) async {
    await open(tester);
    await goTo(tester, '/bookings');
    clock.instant = clock.instant.add(threshold);
    await goTo(tester, '/bank');
    expect(_server.read, {'orders': 1, 'bookings': 1, 'bank': 1});
    await goTo(tester, '/bookings');
    expect(_server.read['bookings'], 1);
  });

  testWidgets('a read that is still on its way is not asked twice', (tester) async {
    await open(tester);
    await goTo(tester, '/bank');
    clock.instant = clock.instant.add(threshold);
    final answer = _server.hold = Completer<void>();
    await goTo(tester, '/orders');
    await goTo(tester, '/bookings');
    await goTo(tester, '/orders');
    expect(_server.read['orders'], 2);
    answer.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('after a break the list on the screen is read again once the server answers, not before', (tester) async {
    await open(tester);
    clock.instant = clock.instant.add(threshold);
    _server.rows = 'new';
    container.read(oldReadsProvider).cameBack();
    await settle(tester);
    reach.unsure();
    await tester.pump(const Duration(minutes: 5));
    expect(find.text('orders: old'), findsOneWidget, reason: 'without a connection the rows stay');
    expect(_server.read['orders'], 1);

    reach.answered();
    await tester.pumpAndSettle();
    expect(find.text('orders: new'), findsOneWidget);
    expect(_server.read['orders'], 2);
  });

  testWidgets('while a dialog is open nothing under it is read again; once it closes the list is', (tester) async {
    await open(tester);
    final page = tester.element(find.byType(Scaffold));
    unawaited(showAppDialog<void>(context: page, builder: (_) => const AlertDialog(content: TextField())));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'the reason');
    clock.instant = clock.instant.add(threshold);
    container.read(oldReadsProvider).cameBack();
    reach.answered();
    await settle(tester);
    expect(_server.read['orders'], 1);
    expect(find.text('the reason'), findsOneWidget);

    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await tester.pumpAndSettle();
    await settle(tester);
    expect(_server.read['orders'], 2);
  });

  testWidgets('a form with unsaved work keeps what was typed, its list is read when the form is left', (tester) async {
    await open(tester);
    var dirty = true;
    unawaited(
      Navigator.of(tester.element(find.byType(Scaffold))).push(
        MaterialPageRoute<void>(
          builder: (_) => UnsavedChangesGuard(
            isDirty: () => dirty,
            child: Scaffold(body: Consumer(builder: (_, ref, _) => Text('form over ${ref.watch(_orders('ws')).value}'))),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    clock.instant = clock.instant.add(threshold);
    _server.rows = 'new';
    container.read(oldReadsProvider).cameBack();
    reach.answered();
    await settle(tester);
    expect(find.text('form over orders: old'), findsOneWidget);

    dirty = false;
    Navigator.of(tester.element(find.textContaining('form over'))).pop();
    router.go('/bank');
    await tester.pumpAndSettle();
    await goTo(tester, '/orders');
    expect(find.text('orders: new'), findsOneWidget);
  });

  testWidgets('what the figures of a page are worked out from is read again after a break, not at each opening', (tester) async {
    await open(tester);
    container.listen(_matches, (_, _) {});
    await tester.pump();
    clock.instant = clock.instant.add(threshold);
    await goTo(tester, '/bank');
    expect(_server.read['matches'], 1);
    container.read(oldReadsProvider).cameBack();
    reach.answered();
    await settle(tester);
    expect(_server.read['matches'], 2);
  });
}
