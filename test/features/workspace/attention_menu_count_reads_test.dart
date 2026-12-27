// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the number in the menu costs after a save. The menu is on every page,
// so its count must not read the whole of What needs you again for one change:
// it reads the sources the change touched, once the person pauses, and never
// twice within half a minute. The page behind the number stays immediate.
import 'dart:async';

import 'package:deskilo/app/attention_wiring.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/realtime/invalidation_map.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/purchase_approval_reads.dart';
import 'package:deskilo/features/money/providers/accounting_connection_providers.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart'
    show bankStatementsProvider;
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_rentals_providers.dart';
import 'package:deskilo/features/money/providers/einvoice_arrival_providers.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/money/providers/finance_overview_provider.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/sessions/providers/member_absence_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/attention_sources.dart';
import 'package:deskilo/features/workspace/providers/local_setup_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';

/// The time of the test: a fixed morning, moved on by every pumped second.
class _PumpedClock implements Clock {
  _PumpedClock(this._tester) : _start = _tester.binding.clock.now();

  final WidgetTester _tester;
  final DateTime _start;

  @override
  DateTime now() => DateTime.utc(
    2026,
    12,
    10,
    9,
  ).add(_tester.binding.clock.now().difference(_start));
}

/// Money whose bills are counted, by member.
class _Money extends DemoMoney {
  @override
  DemoInvoiceQueries get invoiceQueries => bills;
  late final bills = _Bills(this);
}

class _Bills extends DemoInvoiceQueries {
  // ignore: use_super_parameters
  _Bills(DemoMoney money) : super(money);

  /// The members whose bill was asked, in order.
  final asked = <String>[];

  /// The invoices of the business.
  List<Invoice> archive = const [];

  @override
  Future<List<Invoice>> fetchInvoices(String workspaceId) async => archive;

  @override
  Future<({List<InvoiceLine> lines, int totalCents})> previewInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
  }) async {
    asked.add(memberId);
    return (
      lines: const [InvoiceLine(label: 'Desk', amountCents: 1200)],
      totalCents: 1200,
    );
  }
}

/// The setup of a business, counting how often its status is asked.
class _Setup extends FakeLocalSetupRepository {
  _Setup({required bool finished}) : super(status: _status(finished: finished));

  int asked = 0;

  @override
  Future<SetupStatus> setupStatus(String workspaceId) {
    asked++;
    return super.setupStatus(workspaceId);
  }
}

/// A setup with one step, done or still to do.
SetupStatus _status({required bool finished}) => SetupStatus.fromJson({
  'first_goal': {
    'goal': 'invoice',
    'steps': ['basics'],
    'reached': finished,
  },
  'steps': [
    {
      'step': 'basics',
      'milestone': 'bookable',
      'required': true,
      'state': finished ? 'ready' : 'needs_configuration',
      'route': '/setup/step/basics',
    },
  ],
  'milestones': [
    {
      'milestone': 'bookable',
      'applies': true,
      'required': 1,
      'ready': finished ? 1 : 0,
      'reached': finished,
    },
  ],
});

/// The person's documents, none; [_asked] is told of every reading.
class _Finances extends FinanceOverviewComposer {
  _Finances(this._asked);

  final void Function() _asked;

  @override
  Future<FinanceOverview> build() async {
    _asked();
    return const FinanceOverview();
  }
}

/// An empty answer for the reads the test scope has no repository of its own
/// for. A source that cannot be read is read again after any change, which
/// would hide what the change itself costs.
final _nothingWaits = <Override>[
  purchaseApprovalPageProvider.overrideWith(
    (ref, key) async =>
        const PurchaseApprovalPage(rows: [], count: 0, version: 'v0'),
  ),
  eInvoiceInboxProvider.overrideWith((ref, id) async => const []),
  eInvoiceDeliveriesProvider.overrideWith((ref, id) async => const []),
  bankStatementsProvider.overrideWith((ref, id) async => const []),
  accountingConnectionsProvider.overrideWith((ref, id) async => const []),
  stockLowProvider.overrideWith((ref, id) async => const []),
  stockCountsProvider.overrideWith((ref, id) async => const []),
  stockCountTasksProvider.overrideWith((ref, id) async => const []),
  openTransfersProvider.overrideWith((ref, id) async => const []),
  askedBillingPartyLinksProvider.overrideWith((ref, id) async => const []),
  askedPartyLinksProvider.overrideWith((ref, id) async => const []),
];

/// Counts the answers of every provider that reads: each is at least one
/// request, so the sum is what a change costs the server.
final class _Reads extends ProviderObserver {
  final byName = <String, int>{};

  /// The providers that only put other reads together.
  static const _composed = {
    'attentionProvider',
    'myPendingEventsProvider',
    'invoicingOverviewProvider',
    'currentWorkspaceProvider',
  };

  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) {
    if (newValue is! AsyncValue<Object?> || newValue.isLoading) return;
    final provider = context.provider;
    // Has no name: it only sorts the rentals, which are counted themselves.
    if (provider == customersWithRentalsDueProvider) return;
    // Has no name either: it only picks from the absences, which are counted
    // themselves.
    if (provider.from == sessionsWithoutTeacherProvider) return;
    final name = provider.name ?? '${provider.from ?? provider}';
    if (_composed.contains(name) || newValue is AsyncValue<List<List<Attention>>>) {
      return;
    }
    byName.update(name, (n) => n + 1, ifAbsent: () => 1);
  }

  /// How many reads answered since the last [forget].
  int get total => byName.values.fold(0, (sum, n) => sum + n);

  void forget() => byName.clear();
}

/// A person with every feature and permission, in a business whose time is
/// the pumped one, the app's sources replaced by [sources] when given.
List<Override> _scope(
  WidgetTester tester, {
  List<AttentionSource>? sources,
  DemoMoney? money,
  FakeLocalSetupRepository? setup,
}) => [
  for (final o in standardTestOverrides(
    workspace: FakeWorkspaceRepository.withWorkspace(),
    clock: _PumpedClock(tester),
    money: money,
    localSetup: setup,
  ))
    // A container takes one override per provider.
    if (sources == null || !attentionFromFeatures.contains(o)) o,
  if (sources != null) attentionSourcesProvider.overrideWithValue(sources),
  enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
  myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
  testReadyWorkspaceContext(),
];

/// [n] lines of work of [name], each its own thing.
List<Attention> _work(String name, int n) => [
  for (var i = 0; i < n; i++)
    Attention(
      kind: AttentionKind.work,
      subject: '$name-$i',
      action: AttentionAction.reorderStock,
    ),
];

/// Work read from the events, and work read from the members: a change of the
/// one table does not touch the other.
class _TwoSources {
  int events = 1;
  int members = 1;
  bool eventsFail = false;

  /// How often each was read.
  int eventsRead = 0;
  int membersRead = 0;

  late final sources = [
    AttentionSource(
      id: 'ofEvents',
      reads: [eventsProvider],
      lines: (ref) async {
        eventsRead++;
        if (eventsFail) throw StateError('no answer');
        return _work('event', events);
      },
    ),
    AttentionSource(
      id: 'ofMembers',
      reads: [workspaceMembersProvider],
      lines: (ref) async {
        membersRead++;
        return _work('member', members);
      },
    ),
  ];
}

/// Tells [container] that [table] changed, as the change feed and the app's
/// own writes do: every provider the shared map lists for it is invalidated.
void _change(ProviderContainer container, String table) {
  for (final p in container.read(invalidationLookupProvider)(table).providers) {
    container.invalidate(p);
  }
}

/// Lets every read under way answer, without letting time pass. A pump without
/// a duration would leave the timers of no length, which providers use, alone.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(Duration.zero);
  }
}

/// The menu alone, as on a page that does not show the list, its first count
/// read. Whoever calls it disposes the container.
Future<ProviderContainer> _menu(
  WidgetTester tester,
  List<Override> overrides, {
  List<ProviderObserver> observers = const [],
}) async {
  final container = ProviderContainer(
    overrides: overrides,
    observers: observers,
  )..listen(attentionMenuCountProvider, (_, _) {});
  await _settle(tester);
  return container;
}

void main() {
  testWidgets('one matched bank line: no bill, no setup status, at most one '
      'finance overview and at most fourteen reads in all', (tester) async {
    final money = _Money();
    final setup = _Setup(finished: true);
    var finances = 0;
    final reads = _Reads();
    final container = await _menu(tester, observers: [reads], [
      ..._scope(tester, money: money, setup: setup),
      ..._nothingWaits,
      // Read from the overview until the installation is known, which would
      // keep it alive here and hide a second reading.
      financeDevelopmentWorkspaceIdsProvider.overrideWithValue(const {}),
      financeOverviewProvider.overrideWith(() => _Finances(() => finances++)),
      workspaceMembersProvider.overrideWith(
        (ref) async => [
          for (var i = 0; i < 26; i++)
            Member(
              id: 'member-$i',
              workspaceId: 'ws-1',
              userId: 'user-$i',
              isAdmin: false,
              isOwner: false,
              status: MemberStatus.active,
            ),
        ],
      ),
    ]);
    expect(money.bills.asked, hasLength(26), reason: 'the first count reads');
    await tester.pump(const Duration(minutes: 1));
    money.bills.asked.clear();
    setup.asked = 0;
    finances = 0;
    reads.forget();

    // The match dialog's own refresh, then the changes the feed brings, each
    // in a batch of its own.
    container
      ..invalidate(bankStatementsProvider('ws-1'))
      ..invalidate(invoiceMatchesProvider)
      ..invalidate(invoicesProvider);
    for (final table in ['ledger_entries', 'invoices', 'events', 'events']) {
      _change(container, table);
      await _settle(tester);
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.pump(const Duration(seconds: 5));
    await _settle(tester);

    expect(money.bills.asked, isEmpty);
    expect(setup.asked, 0);
    expect(finances, lessThanOrEqualTo(1));
    expect(reads.byName, contains('eventsProvider'), reason: 'it did read');
    // Twelve, and one for the absences: one is approved as an event, and may
    // leave a session without a teacher. And one for what the runs could not
    // issue: an invoice ends its row there.
    expect(reads.total, lessThanOrEqualTo(14), reason: '${reads.byName}');
    container.dispose();
  });

  testWidgets('an invoice issued for one member asks the bill of that member '
      'only; after missed changes every bill is asked again', (tester) async {
    final money = _Money();
    final container = await _menu(tester, [
      ..._scope(tester, money: money),
      workspaceMembersProvider.overrideWith(
        (ref) async => [
          for (final id in ['a', 'b', 'c'])
            Member(
              id: id,
              workspaceId: 'ws-1',
              userId: 'user-$id',
              isAdmin: false,
              isOwner: false,
              status: MemberStatus.active,
            ),
        ],
      ),
    ]);
    expect(money.bills.asked, ['a', 'b', 'c']);
    await tester.pump(const Duration(minutes: 1));
    money.bills.asked.clear();

    // The subscription of the month went ahead for b: its usage is left.
    money.bills.archive = [
      Invoice(
        id: 'inv-1',
        workspaceId: 'ws-1',
        memberId: 'b',
        number: '2026-0001',
        title: 'November',
        lines: const [InvoiceLine(label: 'Desk', amountCents: 1000)],
        currency: 'EUR',
        workspaceName: 'Space',
        workspaceAddress: '',
        memberName: 'b',
        memberAddress: '',
        issuerName: 'Space',
        signature: '',
        issuedAt: DateTime.utc(2026, 12, 10),
        totalCents: 1000,
        period: '2026-11',
        kind: InvoiceKind.subscription,
      ),
    ];
    _change(container, 'invoices');
    await tester.pump(const Duration(seconds: 5));
    await _settle(tester);
    expect(money.bills.asked, ['b']);
    final overview = await container.read(invoicingOverviewProvider.future);
    expect(
      {for (final e in overview.toInvoice) e.memberId: e.kind},
      {
        'a': InvoiceKind.full,
        'b': InvoiceKind.usage,
        'c': InvoiceKind.full,
      },
    );
    await tester.pump(const Duration(minutes: 1));
    money.bills.asked.clear();

    // A charge or a booking may change a bill: the open invoicing page asks for it, the number alone does not.
    for (final table in mappedTables) {
      _change(container, table);
    }
    await tester.pump(const Duration(minutes: 1));
    await _settle(tester);
    expect(money.bills.asked, isEmpty);

    for (final table in [...mappedTables, kResyncSignal]) {
      _change(container, table);
    }
    await tester.pump(const Duration(seconds: 5));
    await _settle(tester);
    expect(money.bills.asked, ['a', 'b', 'c']);
    container.dispose();
  });

  testWidgets('ten changes in two seconds give one reading, five seconds after '
      'the last, and only of the source they touched', (tester) async {
    final two = _TwoSources();
    final container = await _menu(tester, _scope(tester, sources: two.sources));
    expect(container.read(attentionMenuCountProvider), 2);
    await tester.pump(const Duration(minutes: 1));

    two.events = 4;
    for (var i = 0; i < 10; i++) {
      _change(container, 'events');
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pump(const Duration(milliseconds: 4600));
    expect(two.eventsRead, 1, reason: 'the person has not paused yet');
    await tester.pump(const Duration(milliseconds: 400));
    await _settle(tester);
    expect(two.eventsRead, 2);
    expect(two.membersRead, 1, reason: 'no change touched the members');
    expect(container.read(attentionMenuCountProvider), 5);
    await tester.pump(const Duration(minutes: 2));
    expect(two.eventsRead, 2);
    container.dispose();
  });

  testWidgets('changes without a pause are read half a minute after the first', (
    tester,
  ) async {
    final two = _TwoSources();
    final container = await _menu(tester, _scope(tester, sources: two.sources));
    await tester.pump(const Duration(minutes: 1));
    for (var i = 0; i < 31; i++) {
      _change(container, 'events');
      await tester.pump(const Duration(seconds: 1));
    }
    expect(two.eventsRead, 2);
    container.dispose();
  });

  testWidgets('a change ten seconds after a reading waits until thirty seconds '
      'are over, and is then read', (tester) async {
    final two = _TwoSources();
    final container = await _menu(tester, _scope(tester, sources: two.sources));
    await tester.pump(const Duration(minutes: 1));
    _change(container, 'events');
    await tester.pump(const Duration(seconds: 5));
    await _settle(tester);
    expect(two.eventsRead, 2);

    await tester.pump(const Duration(seconds: 10));
    two.events = 7;
    _change(container, 'events');
    await tester.pump(const Duration(seconds: 19));
    expect(two.eventsRead, 2, reason: '29 seconds after the reading before');
    expect(container.read(attentionMenuCountProvider), 2);
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    expect(two.eventsRead, 3);
    expect(container.read(attentionMenuCountProvider), 8);
    container.dispose();
  });

  testWidgets('a new member alone starts no reading, and is counted with the '
      'next one', (tester) async {
    final two = _TwoSources();
    final container = await _menu(tester, _scope(tester, sources: two.sources));
    await tester.pump(const Duration(minutes: 1));
    two.members = 3;
    _change(container, 'members');
    await tester.pump(const Duration(minutes: 1));
    expect(two.membersRead, 1);

    _change(container, 'events');
    await tester.pump(const Duration(seconds: 5));
    await _settle(tester);
    expect(two.membersRead, 2);
    expect(container.read(attentionMenuCountProvider), 4);
    container.dispose();
  });

  testWidgets('while What needs you is open it reads at once, and the menu '
      'follows it at no cost', (tester) async {
    final two = _TwoSources();
    final container = await _menu(tester, _scope(tester, sources: two.sources));
    final page = container.listen(attentionProvider, (_, _) {});
    await _settle(tester);
    final before = two.eventsRead;

    two.events = 6;
    _change(container, 'events');
    await _settle(tester);
    expect(page.read().value, hasLength(7));
    expect(container.read(attentionMenuCountProvider), 7);
    expect(two.eventsRead, before + 1);
    await tester.pump(const Duration(minutes: 1));
    expect(two.eventsRead, before + 1, reason: 'the menu read nothing itself');
    container.dispose();
  });

  testWidgets('a source that fails keeps its number, and is read again with '
      'the next change', (tester) async {
    final two = _TwoSources()..events = 5;
    final container = await _menu(tester, _scope(tester, sources: two.sources));
    expect(container.read(attentionMenuCountProvider), 6);
    await tester.pump(const Duration(minutes: 1));

    two.eventsFail = true;
    _change(container, 'events');
    await tester.pump(const Duration(seconds: 5));
    await _settle(tester);
    expect(two.eventsRead, 2, reason: 'it was asked');
    expect(container.read(attentionMenuCountProvider), 6);

    await tester.pump(const Duration(minutes: 1));
    two
      ..eventsFail = false
      ..events = 1;
    _change(container, 'events');
    await tester.pump(const Duration(seconds: 5));
    await _settle(tester);
    expect(container.read(attentionMenuCountProvider), 2);
    container.dispose();
  });

  testWidgets('a change of business counts at once, starts from none and keeps '
      'no answer of the business before', (tester) async {
    final here = (await FakeWorkspaceRepository.withWorkspace()
            .fetchMyWorkspaces())
        .first;
    var open = here;
    final hold = Completer<void>();
    final source = AttentionSource(
      id: 'ofEvents',
      reads: [eventsProvider],
      lines: (ref) async {
        final business = await ref.watch(currentWorkspaceProvider.future);
        if (business?.id != here.id) await hold.future;
        return _work('event', business?.id == here.id ? 5 : 2);
      },
    );
    final container = await _menu(tester, [
      ..._scope(tester, sources: [source]),
      currentWorkspaceProvider.overrideWith((ref) async => open),
    ]);
    expect(container.read(attentionMenuCountProvider), 5);
    // A change of the old business is still waiting to be read.
    _change(container, 'events');

    open = Workspace(
      id: 'ws-2',
      name: 'The other one',
      countryCode: here.countryCode,
      currencyCode: here.currencyCode,
      timezone: here.timezone,
      inviteCode: 'CODE2',
    );
    final seen = <int>[];
    container
      ..listen(attentionMenuCountProvider, (_, n) => seen.add(n))
      ..invalidate(currentWorkspaceProvider);
    await _settle(tester);
    expect(container.read(attentionMenuCountProvider), 0);
    hold.complete();
    await _settle(tester);
    expect(container.read(attentionMenuCountProvider), 2);
    expect(seen, [0, 2], reason: 'never the number of the business before');
    container.dispose();
  });

  testWidgets('a finished setup is not asked for again until the setup is '
      'opened', (tester) async {
    final setup = _Setup(finished: true);
    final all = ProviderContainer(overrides: standardTestOverrides());
    final source = all
        .read(attentionSourcesProvider)
        .firstWhere((s) => s.id == 'setup');
    all.dispose();
    final container = await _menu(
      tester,
      _scope(tester, setup: setup, sources: [source]),
    );
    expect(setup.asked, 1);

    /// A change that touches the setup, read with the one that follows it.
    Future<void> changed() async {
      await tester.pump(const Duration(minutes: 1));
      _change(container, 'services');
      _change(container, 'events');
      await tester.pump(const Duration(seconds: 5));
      await _settle(tester);
    }

    await changed();
    expect(setup.asked, 1);

    // The person opens the setup, which now has a step to do.
    setup.status = _status(finished: false);
    final page = container.listen(workspaceSetupStatusProvider('ws-1'), (_, _) {});
    await _settle(tester);
    page.close();
    await _settle(tester);
    expect(setup.asked, 2);
    await changed();
    expect(setup.asked, 3);
    expect(container.read(attentionMenuCountProvider), 1);
    await changed();
    expect(setup.asked, 4, reason: 'an unfinished setup is read each time');
    container.dispose();
  });

  testWidgets('a source no change reports on is read along once its answer is '
      'five minutes old', (tester) async {
    var asked = 0;
    final container = await _menu(
      tester,
      _scope(tester, sources: [
        ..._TwoSources().sources,
        AttentionSource(
          id: 'ofNoTable',
          lines: (ref) async {
            asked++;
            return _work('silent', asked);
          },
        ),
      ]),
    );
    addTearDown(container.dispose);
    expect(asked, 1);

    Future<void> changed(Duration after) async {
      await tester.pump(after);
      _change(container, 'events');
      await tester.pump(const Duration(seconds: 5));
      await _settle(tester);
    }

    await changed(const Duration(minutes: 1));
    expect(asked, 1, reason: 'its answer is a minute old');
    await changed(const Duration(minutes: 5));
    expect(asked, 2, reason: 'nothing else would tell of it');
    expect(container.read(attentionMenuCountProvider), 4);
    await changed(const Duration(minutes: 1));
    expect(asked, 2);
  });

  testWidgets('without a change no timer runs', (tester) async {
    final container = await _menu(
      tester,
      _scope(tester, sources: _TwoSources().sources),
    );
    // Disposed after the test, which fails when a timer is still pending.
    addTearDown(container.dispose);
    expect(container.read(attentionMenuCountProvider), 2);
  });
}
