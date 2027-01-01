// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2557 C5 — Me › Finances reads every connected host my personal account
// names, each with its own client and its own state: one that answers adds
// its documents and is named in the coverage, one that does not is named
// with its own Try again while the others stay, the reads are bounded by
// the personal limits, and an answer that arrives after the account
// changed never lands. On a phone an amount hides until asked, and
// Outstanding is newest first under each of its headings, with the
// qualified id breaking a tie.
import 'dart:async';
import 'dart:math' as math;

import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/session/session_source.dart';
import 'package:deskilo/core/ui/me_kit/me_says.dart' show MeHeading;
import 'package:deskilo/features/money/domain/account_activity.dart';
import 'package:deskilo/features/money/domain/finance_hosts.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/own_finance_csv.dart';
import 'package:deskilo/features/money/presentation/screens/my_finances_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/finances_lists.dart' show FinancesList;
import 'package:deskilo/features/money/providers/finance_host_providers.dart';
import 'package:deskilo/features/money/providers/finance_overview_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/my_finances_screen.dart' show invoice;
import '../../helpers/until_true.dart';

/// The personal home, counting its reads.
class _Home extends FakeAccountActivityRepository {
  int reads = 0;

  @override
  Future<FinanceOverview> overview() {
    reads++;
    return super.overview();
  }
}

/// The connected hosts, each answering for itself: an answer set by the
/// test, a failure, or a read held open until the test completes it.
bool _allAnswered(FinanceOverview? overview) =>
    overview != null &&
    overview.hosts.isNotEmpty &&
    overview.hosts.every((h) => h.status == FinanceHostStatus.answered);

Future<void> _signedInAs(ProviderContainer container, String person) =>
    untilTrue(
      () => container.read(sessionStateProvider).value == person,
      reason: 'the account signs in',
    );

class _Reader implements FinanceHostReader {
  final answers = <String, FinanceOverview>{};
  final down = <String>{};
  final held = <String, Completer<FinanceOverview>>{};
  final reads = <String, int>{};
  int running = 0;
  int mostAtOnce = 0;

  Completer<FinanceOverview> hold(String id) => held[id] = Completer();

  @override
  Future<FinanceOverview> overview(FinanceHost host) async {
    final id = host.installationId;
    reads[id] = (reads[id] ?? 0) + 1;
    running++;
    mostAtOnce = math.max(mostAtOnce, running);
    try {
      final wait = held.remove(id);
      if (wait != null) return await wait.future;
      if (down.contains(id)) throw const FinanceHostUnavailable('down');
      return answers[id] ?? const FinanceOverview();
    } finally {
      running--;
    }
  }

  @override
  Future<List<AccountActivity>> activity(
    FinanceHost host,
    AccountActivityKind kind, {
    ActivityCursor? before,
  }) async => const [];
}

const _here = FinanceHost(
  installationId: 'inst-home',
  workspaceIds: ['ws-Office A'],
  hostedHere: true,
  labels: ['Office A'],
);
const _lyon = FinanceHost(
  installationId: 'inst-b',
  workspaceIds: ['ws-Lyon'],
  labels: ['Lyon'],
);
const _nice = FinanceHost(
  installationId: 'inst-c',
  workspaceIds: ['ws-Nice'],
  labels: ['Nice'],
);

List<Override> _overrides(
  _Home home,
  _Reader reader, {
  int concurrency = 2,
  Duration timeout = const Duration(seconds: 5),
  bool withoutLimits = false,
  List<FinanceHost> hosts = const [_here, _lyon, _nice],
}) => [
  ...standardTestOverrides(
    auth: FakeAuthRepository.signedIn(),
    accountActivity: home,
  ),
  financeHostsProvider.overrideWith((ref) async => hosts),
  financeHostReaderProvider.overrideWithValue(reader),
  financeReadLimitsProvider.overrideWith(
    (ref) async => withoutLimits
        ? throw const FinanceHostUnavailable('no limits')
        : FinanceReadLimits(concurrency: concurrency, timeout: timeout),
  ),
];

Future<void> _pump(
  WidgetTester tester,
  _Home home,
  _Reader reader, {
  Size size = const Size(1440, 1400),
  Duration timeout = const Duration(seconds: 5),
}) async {
  await pumpApp(
    tester,
    const MyFinancesScreen(),
    size: size,
    overrides: _overrides(home, reader, timeout: timeout),
  );
  await tester.pumpAndSettle();
}

_Home _homeWith(List<FinanceInvoice> invoices) =>
    _Home()..financeOverview = FinanceOverview(invoices: invoices);

_Reader _hosts() => _Reader()
  ..answers['inst-b'] = FinanceOverview(invoices: [invoice('b1', ws: 'Lyon')])
  ..answers['inst-c'] = FinanceOverview(invoices: [invoice('c1', ws: 'Nice')]);

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  test('two answered installations retain equal local finance ids in either order', () async {
    for (final reversed in [false, true]) {
      final reader = _Reader();
      final first = reader.hold(_lyon.installationId);
      final second = reader.hold(_nice.installationId);
      FinanceOverview answer(int amount, String label) => FinanceOverview(
        invoices: [invoice('shared-invoice', ws: 'Shared', total: amount)],
        reminders: [FinanceReminder(
          id: 'shared-reminder', invoiceId: 'shared-invoice',
          invoiceNumber: label, workspaceName: 'Shared',
          sentAt: DateTime.utc(2026, 9), level: 1, automatic: false,
        )],
        payments: [AccountActivity(
          id: 'shared-payment', workspaceId: 'ws-Shared',
          workspaceName: 'Shared', occurredAt: DateTime.utc(2026, 9),
          reference: label, description: '', currency: 'EUR', status: 'paid',
          amountCents: amount,
        )],
      );
      final container = ProviderContainer(overrides: _overrides(_Home(), reader));
      final subscription = container.listen(financeOverviewProvider, (_, _) {});
      try {
        await container.read(financeOverviewProvider.future);
        final answers = [(first, answer(10000, 'A')), (second, answer(3000, 'B'))];
        for (final (held, value) in reversed ? answers.reversed : answers) {
          held.complete(value);
          await Future<void>.delayed(Duration.zero);
        }
        await container.read(financeOverviewProvider.notifier).settled();
        final result = container.read(financeOverviewProvider).requireValue;
        expect(result.invoices.map((i) => i.totalCents), [10000, 3000]);
        expect(result.reminders.map((r) => r.invoiceNumber), ['A', 'B']);
        expect(result.payments.map((p) => p.amountCents), [10000, 3000]);
      } finally {
        subscription.close();
        container.dispose();
      }
    }
  });

  test('two aliases of a verified installation are read once', () async {
    final reader = _hosts();
    final container = ProviderContainer(overrides: _overrides(_Home(), reader, hosts: [_lyon, _lyon]));
    final subscription = container.listen(financeOverviewProvider, (_, _) {});
    try {
      await container.read(financeOverviewProvider.future);
      await container.read(financeOverviewProvider.notifier).settled();
      final result = container.read(financeOverviewProvider).requireValue;
      expect(reader.reads[_lyon.installationId], 1);
      expect(result.hosts, hasLength(1));
      expect(result.invoices, hasLength(1));
    } finally {
      subscription.close();
      container.dispose();
    }
  });

  testWidgets('every connected host my account names adds its own '
      'documents and is named in the coverage; the home\'s own '
      'installation is not asked again', (tester) async {
    final home = _homeWith([invoice('p1')]);
    final reader = _hosts();
    await _pump(tester, home, reader);

    for (final id in ['p1', 'b1', 'c1']) {
      expect(_key('finances-invoice-$id'), findsOneWidget, reason: id);
    }
    expect(
      find.descendant(
        of: _key('finances-coverage-host-inst-b'),
        matching: find.textContaining('Lyon: 1 document'),
      ),
      findsOneWidget,
    );
    expect(_key('finances-coverage-host-inst-c'), findsOneWidget);
    expect(home.reads, 1);
    expect(reader.reads, {'inst-b': 1, 'inst-c': 1});
  });

  testWidgets('a host that does not answer is named with its own Try '
      'again; the others stay, and only that host is read again', (
    tester,
  ) async {
    final home = _homeWith([invoice('p1')]);
    final reader = _hosts()..down.add('inst-c');
    await _pump(tester, home, reader);

    final banner = _key('finances-source-unavailable-inst-c');
    expect(banner, findsOneWidget);
    expect(
      find.descendant(of: banner, matching: find.textContaining('Nice')),
      findsOneWidget,
    );
    expect(_key('finances-invoice-p1'), findsOneWidget);
    expect(_key('finances-invoice-b1'), findsOneWidget);
    expect(_key('finances-invoice-c1'), findsNothing);
    expect(_key('finances-retry'), findsNothing,
        reason: 'one host down is not the whole overview failing');
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MyFinancesScreen)),
    );
    expect(
      ownFinanceCsvLines(container.read(financeOverviewProvider).value!),
      contains('"# unavailable_source","Nice",,,,,,,,,,,,,,,,,'),
      reason: 'the file says which host it lacks',
    );

    reader.down.clear();
    await tester.tap(
      find.descendant(of: banner, matching: find.text('Try again')),
    );
    await tester.pumpAndSettle();
    expect(banner, findsNothing);
    expect(_key('finances-invoice-c1'), findsOneWidget);
    expect(reader.reads, {'inst-b': 1, 'inst-c': 2});
    expect(home.reads, 1, reason: 'the other hosts keep their own state');
  });

  testWidgets('a host that does not answer within the personal timeout is '
      'named, not waited for', (tester) async {
    final reader = _hosts()..hold('inst-b');
    await pumpApp(
      tester,
      const MyFinancesScreen(),
      size: const Size(1440, 1400),
      overrides: _overrides(
        _homeWith([invoice('p1')]),
        reader,
        timeout: const Duration(seconds: 3),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(_key('finances-coverage-reading-inst-b'), findsOneWidget);
    expect(_key('finances-invoice-c1'), findsOneWidget,
        reason: 'a healthy host renders while another stalls');
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(_key('finances-coverage-reading-inst-b'), findsNothing);
    expect(_key('finances-source-unavailable-inst-b'), findsOneWidget);
  });

  test('at most personal.read_concurrency hosts are read at once', () async {
    final reader = _Reader();
    final lyon = reader.hold('inst-b');
    final nice = reader.hold('inst-c');
    final container = ProviderContainer(
      overrides: _overrides(_homeWith(const []), reader, concurrency: 1),
    );
    addTearDown(container.dispose);
    final sub = container.listen(financeOverviewProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    await container.read(financeOverviewProvider.future);
    await untilTrue(() => reader.running == 1, reason: 'a host is read');
    expect(reader.running, 1);
    lyon.complete(const FinanceOverview());
    await untilTrue(() => reader.reads['inst-c'] == 1,
        reason: 'the second host is read once the first answered');
    expect(reader.reads, {'inst-b': 1, 'inst-c': 1});
    nice.complete(const FinanceOverview());
    await untilTrue(
      () => _allAnswered(container.read(financeOverviewProvider).value),
      reason: 'both hosts answered',
    );
    expect(reader.mostAtOnce, 1);
    final hosts = container.read(financeOverviewProvider).value!.hosts;
    expect(hosts.map((h) => h.status), [
      FinanceHostStatus.answered,
      FinanceHostStatus.answered,
    ]);
  });

  test('without the personal limits every connected host is named as not '
      'read; the home\'s documents stay', () async {
    final reader = _hosts();
    final container = ProviderContainer(
      overrides: _overrides(
        _homeWith([invoice('p1')]),
        reader,
        withoutLimits: true,
      ),
    );
    addTearDown(container.dispose);
    final sub = container.listen(financeOverviewProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    final overview = await container.read(financeOverviewProvider.future);
    expect(overview.invoices.map((i) => i.id), ['p1']);
    expect(overview.hosts.map((h) => h.status), [
      FinanceHostStatus.failed,
      FinanceHostStatus.failed,
    ]);
    expect(overview.notAnswered, ['Lyon', 'Nice']);
    expect(reader.reads, isEmpty);
  });

  test('an answer that arrives after the account changed never lands', () async {
    final session = StreamController<String?>.broadcast();
    addTearDown(session.close);
    final reader = _Reader();
    final stale = reader.hold('inst-b');
    final container = ProviderContainer(
      overrides: [
        ..._overrides(_homeWith(const []), reader),
        sessionStateProvider.overrideWith((ref) => session.stream),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(financeOverviewProvider, (_, _) {});
    addTearDown(sub.close);
    final signedIn = container.listen(sessionStateProvider, (_, _) {});
    addTearDown(signedIn.close);
    session.add('person-1');
    await _signedInAs(container, 'person-1');
    await container.read(financeOverviewProvider.future);
    await untilTrue(() => reader.reads['inst-b'] == 1,
        reason: 'the first account\'s read is out');

    // Another account signs in; its read of the same host waits.
    final fresh = reader.hold('inst-b');
    session.add('person-2');
    await _signedInAs(container, 'person-2');
    await container.read(financeOverviewProvider.future);
    await untilTrue(() => reader.reads['inst-b'] == 2,
        reason: 'the second account\'s read is out');

    stale.complete(FinanceOverview(invoices: [invoice('old', ws: 'Lyon')]));
    await pumpEventQueue();
    var now = container.read(financeOverviewProvider).value!;
    expect(now.invoices, isEmpty,
        reason: 'the first account\'s documents never fill the second\'s view');
    expect(
      now.hosts.firstWhere((h) => h.host == _lyon).status,
      FinanceHostStatus.reading,
    );

    fresh.complete(FinanceOverview(invoices: [invoice('new', ws: 'Lyon')]));
    await untilTrue(
      () => (container.read(financeOverviewProvider).value?.invoices ?? [])
          .isNotEmpty,
      reason: 'the second account\'s documents land',
    );
    now = container.read(financeOverviewProvider).value!;
    expect(now.invoices.map((i) => i.id), ['new']);
  });

  test('two hosts\' equal local ids in different workspaces are two '
      'documents; the same qualified id is one', () {
    final merged = FinanceOverview(invoices: [invoice('1')]).merge(
      FinanceOverview(
        invoices: [invoice('1', ws: 'Lyon'), invoice('1')],
      ),
    );
    expect(
      merged.invoices.map((i) => '${i.workspaceId}:${i.id}'),
      ['ws-Lyon:1', 'ws-Office A:1'],
    );
  });

  testWidgets('on a phone an invoice hides its amount until asked, and hides '
      'it again', (tester) async {
    await _pump(
      tester,
      _homeWith([invoice('p1', total: 12345)]),
      _Reader(),
      size: const Size(390, 844),
    );
    final amount = _key('finances-amount-p1');
    expect(
      find.descendant(of: amount, matching: find.text('EUR ••••')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: amount, matching: find.textContaining('123')),
      findsNothing,
    );
    await tester.tap(amount);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: amount, matching: find.textContaining('123.45')),
      findsOneWidget,
    );
    await tester.tap(amount);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: amount, matching: find.text('EUR ••••')),
      findsOneWidget,
    );
  });

  testWidgets('a wide row shows its amount', (tester) async {
    await _pump(tester, _homeWith([invoice('p1', total: 12345)]), _Reader());
    expect(_key('finances-amount-p1'), findsNothing);
    expect(
      find.descendant(
        of: _key('finances-invoice-p1'),
        matching: find.textContaining('123.45'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Outstanding is what is late before what is still to pay, each '
      'newest first; the qualified id breaks a tie', (tester) async {
    FinanceInvoice dated(String id, String ws, DateTime at, {DateTime? due}) => FinanceInvoice(
      timezone: 'Europe/Paris',
      id: id,
      workspaceId: 'ws-$ws',
      workspaceName: ws,
      number: 'INV-$id',
      issuedAt: at,
      dueOn: due,
      totalCents: 100,
      paidCents: 0,
      currency: 'EUR',
      state: FinanceState.open,
    );
    await _pump(
      tester,
      _homeWith([
        // An earlier due date does not move a document up, unless it is late.
        dated('old', 'Office A', DateTime.utc(2026, 1, 5), due: DateTime(2026, 6, 2)),
        dated('late-old', 'Office A', DateTime.utc(2025, 11, 5), due: DateTime(2026, 1, 2)),
        dated('2', 'Office A', DateTime.utc(2026, 9)),
        dated('2', 'Lyon', DateTime.utc(2026, 9)),
        dated('late-new', 'Office A', DateTime.utc(2026, 2, 5), due: DateTime(2026, 3, 2)),
        dated('new', 'Office A', DateTime.utc(2026, 10)),
      ]),
      _Reader(),
    );
    // What stands in the list from top to bottom: its headings and its documents.
    final things = find
        .descendant(
          of: find.byType(FinancesList),
          matching: find.byWidgetPredicate((w) {
            final key = w.key;
            return w is MeHeading || key is ValueKey<String> && key.value.startsWith('finances-invoice-');
          }),
        )
        .evaluate();
    bool says(Element thing, Finder text) =>
        find.descendant(of: find.byWidget(thing.widget), matching: text).evaluate().isNotEmpty;
    final order = [
      for (final thing in things)
        if (thing.widget case MeHeading(:final text))
          text
        else
          tester
              .widget<Text>(
                find.descendant(of: find.byWidget(thing.widget), matching: find.textContaining('INV-')),
              )
              .data,
    ];
    expect(order, [
      'Overdue',
      'INV-late-new',
      'INV-late-old',
      'To pay',
      'INV-new',
      'INV-2',
      'INV-2',
      'INV-old',
    ]);
    final workspaces = [
      for (final thing in things)
        if (says(thing, find.text('INV-2')))
          if (says(thing, find.textContaining(RegExp('^Lyon · ')))) 'Lyon' else 'Office A',
    ];
    expect(workspaces, ['Lyon', 'Office A'],
        reason: 'ws-Lyon sorts before ws-Office A on the same day');
  });

  group('C6 — payments and reminders on every host', () {
    testWidgets('a connected host adds its own payments and reminders, '
        'beside the home\'s', (tester) async {
      final home = _homeWith([invoice('p1')])
        ..records[AccountActivityKind.payments] = [_payment('pay-home')];
      final reader = _hosts()
        ..answers['inst-b'] = FinanceOverview(
          invoices: [invoice('b1', ws: 'Lyon')],
          reminders: [_reminder('r-b', 'b1')],
          payments: [_payment('pay-b', ws: 'Lyon')],
        );
      await _pump(tester, home, reader);

      await _tab(tester, 'finances-tab-payments');
      expect(_key('finances-payment-pay-home'), findsOneWidget);
      expect(_key('finances-payment-pay-b'), findsOneWidget);

      await _tab(tester, 'finances-tab-reminders');
      expect(_key('finances-reminder-r-b'), findsOneWidget);
    });

    testWidgets('a host that does not answer adds no payments and is named; '
        'its Try again brings them', (tester) async {
      final home = _homeWith([invoice('p1')])
        ..records[AccountActivityKind.payments] = [_payment('pay-home')];
      final reader = _hosts()
        ..answers['inst-c'] = FinanceOverview(
          invoices: [invoice('c1', ws: 'Nice')],
          payments: [_payment('pay-c', ws: 'Nice')],
        )
        ..down.add('inst-c');
      await _pump(tester, home, reader);
      await _tab(tester, 'finances-tab-payments');
      expect(_key('finances-payment-pay-home'), findsOneWidget);
      expect(_key('finances-payment-pay-c'), findsNothing);
      final banner = _key('finances-source-unavailable-inst-c');
      expect(banner, findsOneWidget);

      reader.down.clear();
      await tester.tap(
        find.descendant(of: banner, matching: find.text('Try again')),
      );
      await tester.pumpAndSettle();
      expect(_key('finances-payment-pay-c'), findsOneWidget);
      expect(reader.reads, {'inst-b': 1, 'inst-c': 2});
    });

    test('a reminder follows its invoice by workspace and id: an equal '
        'local id on another host is another reminder', () {
      final merged = FinanceOverview(
        invoices: [invoice('1')],
        reminders: [_reminder('r1', '1', ws: 'Office A')],
        payments: [_payment('p')],
      ).merge(
        FinanceOverview(
          invoices: [invoice('1', ws: 'Lyon')],
          reminders: [_reminder('r1', '1', ws: 'Office A')],
          payments: [_payment('p', ws: 'Lyon'), _payment('p')],
        ),
      );
      expect(
        merged.reminders.map((r) => '${r.workspaceId}:${r.id}'),
        ['ws-Lyon:r1', 'ws-Office A:r1'],
      );
      expect(
        merged.inWorkspace('ws-Lyon').reminders.map((r) => r.workspaceId),
        ['ws-Lyon'],
        reason: 'Office A\'s reminder of its own invoice 1 stays there',
      );
      expect(
        merged.payments.map((p) => '${p.workspaceId}:${p.id}'),
        ['ws-Lyon:p', 'ws-Office A:p'],
      );
    });

    test('payments that arrive after the account changed never land', () async {
      final session = StreamController<String?>.broadcast();
      addTearDown(session.close);
      final reader = _Reader();
      final stale = reader.hold('inst-b');
      final container = ProviderContainer(
        overrides: [
          ..._overrides(_homeWith(const []), reader),
          sessionStateProvider.overrideWith((ref) => session.stream),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(financeOverviewProvider, (_, _) {});
      addTearDown(sub.close);
      final signedIn = container.listen(sessionStateProvider, (_, _) {});
      addTearDown(signedIn.close);
      session.add('person-1');
      await _signedInAs(container, 'person-1');
      await container.read(financeOverviewProvider.future);
      await untilTrue(() => reader.reads['inst-b'] == 1,
          reason: 'the first account\'s read is out');
      final fresh = reader.hold('inst-b');
      session.add('person-2');
      await _signedInAs(container, 'person-2');
      await container.read(financeOverviewProvider.future);
      await untilTrue(() => reader.reads['inst-b'] == 2,
          reason: 'the second account\'s read is out');

      stale.complete(
        FinanceOverview(
          payments: [_payment('old', ws: 'Lyon')],
          reminders: [_reminder('r-old', 'x')],
        ),
      );
      await pumpEventQueue();
      var now = container.read(financeOverviewProvider).value!;
      expect(now.payments, isEmpty);
      expect(now.reminders, isEmpty);

      fresh.complete(FinanceOverview(payments: [_payment('new', ws: 'Lyon')]));
      await untilTrue(
        () => (container.read(financeOverviewProvider).value?.payments ?? [])
            .isNotEmpty,
        reason: 'the second account\'s payments land',
      );
      now = container.read(financeOverviewProvider).value!;
      expect(now.payments.map((p) => p.id), ['new']);
    });
  });

  group('C6 — a pull-to-refresh waits for every host', () {
    /// Pulls the list; [onEnd] runs once the refresh has ended.
    Future<void> pull(WidgetTester tester, void Function() onEnd) async {
      final indicator = tester.state<RefreshIndicatorState>(
        find.byType(RefreshIndicator).first,
      );
      unawaited(indicator.show().then((_) => onEnd()));
      await tester.pump();
    }

    testWidgets('it ends once the held host has answered, with that host\'s '
        'documents', (tester) async {
      final reader = _hosts()..down.add('inst-c');
      await _pump(tester, _homeWith([invoice('p1')]), reader);
      expect(_key('finances-source-unavailable-inst-c'), findsOneWidget);

      reader.down.clear();
      final lyon = reader.hold('inst-b');
      var ended = false;
      await pull(tester, () => ended = true);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(ended, isFalse, reason: 'Lyon is still being read');

      lyon.complete(FinanceOverview(invoices: [invoice('b2', ws: 'Lyon')]));
      await tester.pumpAndSettle();
      expect(ended, isTrue);
      expect(_key('finances-invoice-b2'), findsOneWidget);
      expect(_key('finances-invoice-c1'), findsOneWidget,
          reason: 'the host that failed before answers on the refresh');
      expect(_key('finances-source-unavailable-inst-c'), findsNothing);
    });

    testWidgets('a host that never answers ends it at its own timeout, '
        'named', (tester) async {
      final reader = _hosts();
      await _pump(
        tester,
        _homeWith([invoice('p1')]),
        reader,
        timeout: const Duration(seconds: 3),
      );
      reader.hold('inst-b');
      var ended = false;
      await pull(tester, () => ended = true);
      await tester.pump(const Duration(seconds: 1));
      expect(ended, isFalse);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(ended, isTrue);
      expect(_key('finances-source-unavailable-inst-b'), findsOneWidget);
      expect(_key('finances-invoice-c1'), findsOneWidget);
    });
  });
}

/// Shows the view of the chip [key].
Future<void> _tab(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  // The view's own read answers; its entries are the next frame.
  await tester.pump();
}

AccountActivity _payment(String id, {String ws = 'Office A'}) =>
    AccountActivity(
      id: id,
      workspaceId: 'ws-$ws',
      workspaceName: ws,
      occurredAt: DateTime.utc(2026, 9, 3),
      reference: 'R-$id',
      description: 'Card',
      currency: 'EUR',
      status: 'succeeded',
      amountCents: 1000,
    );

FinanceReminder _reminder(String id, String invoiceId, {String ws = 'Lyon'}) =>
    FinanceReminder(
      id: id,
      invoiceId: invoiceId,
      invoiceNumber: 'INV-$invoiceId',
      workspaceName: ws,
      sentAt: DateTime.utc(2026, 9, 2),
      level: 1,
      automatic: false,
    );

/// The CSV of [overview], line by line.
List<String> ownFinanceCsvLines(FinanceOverview overview) =>
    String.fromCharCodes(ownFinanceCsv(overview)).split('\r\n');
