// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3785 — the Demo answers every analysis of the catalogue, and its figures
// are the ones its own pages list.
//
//   * The registry: in each of the five spaces, every analysis id of the
//     catalogue reads an answer (a figure, or a figure the rule says is
//     unknown) unless it is named in `demoServerOnlyAnalyses`; a new
//     analysis cannot ship with the Demo unable to show it.
//   * The pages: the active memberships are the members list's active
//     rows; the overdue receivables are the invoicing page's overdue
//     amount, per currency, less what a hold sets apart (the server keeps a
//     held invoice out of the figure, `kpi_overdue_receivables` 0536); the
//     operating costs of a month are the operating lines of the documents
//     the purchases page lists for it, per currency.
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/core/demo/data/demo_class_week.dart';
import 'package:deskilo/core/demo/data/demo_money.dart' show demoStudioPilatesMatId;
import 'package:deskilo/core/demo/data/demo_session_kpi.dart';
import 'package:deskilo/core/demo/data/demo_session_sales.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_customer_quote_seed.dart' show demoDeliveredInvoiceId;
import 'package:deskilo/core/demo/seed/demo_pass_invoice.dart';
import 'package:deskilo/core/demo/seed/demo_session_facts.dart';
import 'package:deskilo/core/demo/seed/demo_studio_class_worth.dart';
import 'package:deskilo/core/demo/seed/demo_studio_fees.dart';
import 'package:deskilo/core/demo/seed/demo_studio_given_by.dart';
import 'package:deskilo/core/demo/seed/demo_studio_history_money.dart';
import 'package:deskilo/core/demo/seed/demo_studio_history_seed.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/application/receivables_answers.dart';
import 'package:deskilo/features/money/domain/asset_valuation.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/lease_commitment.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/room_rental.dart';
import 'package:deskilo/features/money/domain/workspace_asset.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/providers/accounting_connection_providers.dart';
import 'package:deskilo/features/money/providers/asset_providers.dart';
import 'package:deskilo/features/money/providers/asset_valuation_providers.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/room_rental_providers.dart';
import 'package:deskilo/features/sessions/data/in_memory_fee_lines.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_result.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_overview.dart';
import 'package:deskilo/features/workspace/domain/kpi_purchases.dart';
import 'package:deskilo/features/workspace/domain/kpi_session_sales.dart';
import 'package:deskilo/features/workspace/domain/kpi_sessions.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/session_kpi_rows.dart';
import 'package:deskilo/features/workspace/domain/session_measure.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/bi_providers.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/overview_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/session_rows_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show InvoiceDay, InvoiceKind;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_analyses.dart';

/// The calendar's "due" items in London: the four quarter invoices, open
/// since they were issued, and the one other unpaid invoice (#3785).
const _londonDueItems = 5;

/// Every space of the Demo's one list: their name and id (#3867).
final _spaces = [for (final key in DemoSpaceKey.listedAtStart) (key.label, key.id)];

/// A container on the Demo with space [id] selected as the space switcher selects it, its overview on.
Future<(ProviderContainer, Workspace)> _open(DemoFixture fixture, String id) async {
  final all = fixture.workspaces.workspaces;
  final i = all.indexWhere((w) => w.id == id);
  all[i] = all[i].copyWith(
    featureFlags: {...all[i].featureFlags, 'workspaceOverview': true},
  );
  final workspace = all[i];
  final container = ProviderContainer(overrides: demoOverrides(fixture));
  addTearDown(container.dispose);
  // held, as the app holds them: the rights are empty until the member is read, and a figure asked before is refused
  container.listen(myPermissionsProvider, (_, _) {});
  await pumpEventQueue();
  await container.read(activeWorkspaceIdProvider.notifier).select(id);
  await pumpEventQueue();
  expect((await container.read(myMemberProvider.future))?.workspaceId, id, reason: 'the visitor is a member there');
  // The space's own features, as the pages read them once it has loaded.
  container.read(enabledFeaturesSyncProvider);
  await container.read(enabledFeaturesProvider.future);
  return (container, workspace);
}

/// The month before [d], as `YYYY-MM`.
String _lastMonth(DateTime d) {
  final m = DateTime(d.year, d.month - 1);
  return yearMonth(m.year, m.month);
}

/// What the lease and rooms pages of space [id] still expect over [months]
/// months from [from]: month by month, each term in force at what its
/// listed occurrence of the month (found by its term, never by its amount)
/// still expects, or at its amount while none is listed; each room rented
/// at a fixed cost per month at what its listed occurrence of the month
/// still expects, or at its cost while none is listed.
Future<int> _stillExpected(
  ProviderContainer container,
  String id,
  DateTime from,
  int months,
) async {
  final commitments = container.read(leaseCommitmentRepositoryProvider);
  final leases = [
    for (final l in await container
        .read(premisesLeaseRepositoryProvider)
        .fetchLeases(id))
      if (l.status != LeaseStatus.draft) l,
  ];
  final rentals = (await container
          .read(roomRentalRepositoryProvider)
          .fetchOverview(id))
      .rentals;
  // #5203 -- and the contracts the business pays itself, as the scheduled expenses page lists them
  final contracts = [
    for (final s in await container.read(expenseRepositoryProvider).fetchExpenseSchedules(id))
      if (s.workspaceId == id && s.isBusinessContract && s.status == ScheduleStatus.active) s,
  ];
  final listed = {
    for (final l in leases)
      l.id: (await commitments.fetchCommitments(id, l.id)).occurrences,
    for (final r in rentals)
      r.id: (await commitments.fetchCommitments(id, r.id)).occurrences,
    for (final c in contracts)
      c.id: (await commitments.fetchCommitments(id, c.id)).occurrences,
  };
  var expected = 0;
  for (var m = 0; m < months; m++) {
    final first = DateTime(from.year, from.month + m);
    final last = DateTime(from.year, from.month + m + 1, 0);
    bool covers(DateTime start, DateTime? end) =>
        !start.isAfter(last) && (end == null || !end.isBefore(first));
    int left(Iterable<CommitmentOccurrence> listed, int amount) {
      final o = listed
          .where((o) => !o.dueOn.isBefore(first) && !o.dueOn.isAfter(last))
          .firstOrNull;
      final rest = o?.remainingCents ?? amount;
      return rest < 0 ? 0 : rest;
    }

    for (final lease in leases) {
      for (final t in lease.terms) {
        expect(t.everyMonths, 1, reason: 'the Demo terms are monthly');
        if (!covers(t.effectiveFrom, t.effectiveTo ?? lease.effectiveEnd)) {
          continue;
        }
        expected += left(
          listed[lease.id]!.where((o) => o.termId == t.id),
          t.amountCents,
        );
      }
    }
    for (final r in rentals) {
      if (r.status != RoomRentalStatus.active ||
          r.costKind != 'fixed_per_period' ||
          r.costCents <= 0 ||
          r.period != 'month' ||
          !covers(r.availableFrom, r.availableUntil)) {
        continue;
      }
      expected += left(listed[r.id]!, r.costCents);
    }
    for (final c in contracts) {
      expect((c.unit, c.every), (ScheduleUnit.month, 1), reason: 'the Demo contracts are monthly');
      if (covers(c.startsOn, c.endsOn)) expected += left(listed[c.id]!, c.amountCents);
    }
  }
  return expected;
}

/// The ids of what space [id] lists on its purchases, lease and register
/// pages.
Future<Set<String>> _recordIds(ProviderContainer container, String id) async =>
    {
      for (final p in await container.read(purchasesProvider(id).future))
        'purchase:${p.id}',
      for (final l in await container
          .read(premisesLeaseRepositoryProvider)
          .fetchLeases(id))
        'lease:${l.id}',
      for (final a in await container
          .read(workspaceAssetRepositoryProvider)
          .fetchAssets(id))
        'asset:${a.id}',
    };

void main() {
  // the page of a document says what its reader may do with it, which reads the settings the app ships with
  TestWidgetsFlutterBinding.ensureInitialized();
  final fixture = DemoFixture.build();

  test('Leipzig keeps its own books: a period closed there, its book profile '
      'and its accounting connection never reach the main space (#3866)', () async {
    final fix = DemoFixture.build();
    var space = fix.workspaces.workspaces.firstWhere((w) => w.id == 'ws-1');
    final container = ProviderContainer(
      overrides: [
        ...demoOverrides(fix),
        currentWorkspaceProvider.overrideWith((ref) async => space),
      ],
    );
    addTearDown(container.dispose);
    Future<void> look(String id) async {
      space = fix.workspaces.workspaces.firstWhere((w) => w.id == id);
      container.invalidate(currentWorkspaceProvider);
      await container.read(currentWorkspaceProvider.future);
    }

    await look('ws-1');
    final mainPeriods = (await container
            .read(bookPeriodRepositoryProvider)
            .fetch('ws-1'))
        .periods
        .length;
    final mainBook = container.read(bookProfileRepositoryProvider);
    expect(
      await container
          .read(accountingConnectionRepositoryProvider)
          .fetchConnections('ws-1'),
      isNotEmpty,
      reason: 'the main space is connected',
    );

    await look('ws-2');
    final books = container.read(bookPeriodRepositoryProvider);
    expect((await books.fetch('ws-2')).periods, isEmpty);
    expect(
      await container
          .read(accountingConnectionRepositoryProvider)
          .fetchConnections('ws-2'),
      isEmpty,
    );
    final day = fix.seededAt;
    await books.close(
      'ws-2',
      DateTime(day.year - 1),
      DateTime(day.year - 1, 1, 31),
    );
    expect((await books.fetch('ws-2')).periods, hasLength(1));
    expect(
      identical(container.read(bookProfileRepositoryProvider), mainBook),
      isFalse,
      reason: "Leipzig's book profile is its own",
    );

    await look('ws-1');
    expect(
      (await container.read(bookPeriodRepositoryProvider).fetch('ws-1')).periods,
      hasLength(mainPeriods),
      reason: 'a period closed in Leipzig is not closed in the main space',
    );
  });

  // #4819 -- the month's supplier figures read from the Demo's own data: its bills carry the date their supplier put
  // on them, and an order sent this month was delivered.
  test('the billing lag and the deliveries of the month have a figure', () async {
    final (container, _) = await _open(fixture, 'ws-1');
    for (final id in ['vendors.billing_lag', 'vendors.delivery']) {
      final r = await container.read(biModuleResultProvider('ws-1', id, const BiQueryContext()).future);
      expect(r.total.current.quality, isNot(contains(KpiQuality.unavailable)), reason: id);
      expect(r.total.current.denominator, greaterThan(0), reason: id);
    }
  });

  // #4819 -- the head is single-currency (its foreign-bill example is Zurich's): no analysis of its month is left
  // unknown for a mix of currencies.
  test('no analysis of the head\'s month is unknown for a mix of currencies', () async {
    final (container, _) = await _open(fixture, 'ws-1');
    for (final module in biModules) {
      if (demoServerOnlyAnalyses.contains(module.id)) continue;
      final r = await container.read(biModuleResultProvider('ws-1', module.id, const BiQueryContext()).future);
      expect(r.total.current.reasons, isNot(contains('currency_mix')), reason: module.id);
    }
  });

  test('the first figures hold what the stock sold, and a second persona reads the same ones', () async {
    final visit = DemoFixture.build();
    final now = visit.seededAt;
    final month = yearMonth(now.year, now.month);
    Future<int?> invoiced() async {
      final (container, _) = await _open(visit, 'ws-1');
      final read = await container.read(financeKpiRepositoryProvider).summary('ws-1', fromMonth: month, toMonth: month);
      return read.invoicedMinor;
    }

    final sold = demoDeliveredInvoiceId(visit.money, 'ws-1');
    expect([for (final i in visit.money.invoices) i.id], contains(sold), reason: 'nobody read the stock, yet its sales are in');
    final before = visit.money.invoices.length;
    final first = await invoiced();
    expect(await invoiced(), first);
    expect(visit.money.invoices, hasLength(before), reason: 'reading the figures writes nothing');
  });

  group('every analysis of the catalogue has a Demo answer', () {
    for (final (name, id) in _spaces) {
      test('in $name', () async {
        final (container, _) = await _open(fixture, id);
        final failed = <String, Object>{};
        for (final module in biModules) {
          if (demoServerOnlyAnalyses.contains(module.id)) continue;
          try {
            final r = await container.read(
              biModuleResultProvider(
                id,
                module.id,
                const BiQueryContext(),
              ).future,
            );
            expect(r.total.current, isA<BiMeasure>());
          } on Object catch (e) {
            failed[module.id] = e;
          }
        }
        expect(
          failed,
          isEmpty,
          reason:
              'an analysis the Demo cannot answer is either computed from '
              'its data or named in demoServerOnlyAnalyses',
        );
      });
    }
  });

  test('London: its quarter invoices fall due in the calendar, frozen at '
      'issue (#3785)', () {
    final calendar = fixture.london.calendar..beforeRead?.call();
    final due = [
      for (final i in calendar.items)
        if (i.kind == CalendarKind.due) i,
    ];
    final quarter = [
      for (final i in fixture.london.money.invoices)
        if (i.number.startsWith('CY-')) i,
    ];
    expect(quarter, hasLength(4));
    for (final i in quarter) {
      expect(
        due.where((d) => d.id == 'cal-due-${i.id}').single.at,
        i.dueOn,
        reason: '${i.number} is due on the day frozen at its issue',
      );
    }
    // The four quarter invoices and the space's one other unpaid one.
    expect(due, hasLength(_londonDueItems));
  });

  group('the figures are the ones the pages list', () {
    for (final (name, id) in _spaces) {
      test('active memberships in $name: the members list', () async {
        final (container, _) = await _open(fixture, id);
        final listed = await container.read(workspaceMembersProvider.future);
        final f = await container
            .read(overviewKpiRepositoryProvider)
            .figure(
              id,
              'people.active_memberships_current',
              fromMonth: yearMonth(
                fixture.seededAt.year,
                fixture.seededAt.month,
              ),
              toMonth: yearMonth(fixture.seededAt.year, fixture.seededAt.month),
            );
        final active = [for (final m in listed) if (m.status == MemberStatus.active && !m.isKiosk) m];
        expect(active, isNotEmpty);
        expect(f.people, active.length);
        expect(f.value, active.where((m) => m.subscriptionPct > 0).length, reason: 'nobody here holds a studio membership');
      });

      test('overdue receivables in $name: the invoicing page', () async {
        final (container, workspace) = await _open(fixture, id);
        // The invoices the page lists, read as its receivables by the
        // page's own reader once the matches, reminders, transmissions,
        // declarations and holds it reads have answered.
        for (final keep in [
          container.listen(invoiceMatchesProvider, (_, _) {}),
          container.listen(invoiceRemindersProvider, (_, _) {}),
          container.listen(invoiceTransmissionsProvider, (_, _) {}),
          container.listen(eventsProvider, (_, _) {}),
          container.listen(dunningHoldsProvider, (_, _) {}),
          container.listen(myMemberProvider, (_, _) {}),
        ]) {
          addTearDown(keep.close);
        }
        await container.read(invoiceMatchesProvider.future);
        await container.read(invoiceRemindersProvider.future);
        await container.read(invoiceTransmissionsProvider.future);
        await container.read(eventsProvider.future);
        await container.read(dunningHoldsProvider.future);
        // The reader's rights decide which invoices the page lists.
        await container.read(myMemberProvider.future);
        final keep = container.listen(invoicingReaderProvider, (_, _) {});
        addTearDown(keep.close);
        final invoices = await container
            .read(invoiceQueriesProvider)
            .fetchInvoices(id);
        final receivables = container
            .read(invoicingReaderProvider)
            .read(invoices);
        final now = container.read(clockProvider).now();
        final today = DateTime(now.year, now.month, now.day);
        final owed = owedOf(receivables.where((r) => !r.onHold), today);
        final month = yearMonth(now.year, now.month);
        final f = await container
            .read(overviewKpiRepositoryProvider)
            .figure(
              id,
              'sales.overdue_receivables',
              fromMonth: month,
              toMonth: month,
            );
        final currency = workspace.currencyCode;
        final page = {
          for (final o in owed)
            o.currency: o.buckets[OwedBucket.overdue]?.minor ?? 0,
        };
        expect(
          page.keys.where((c) => c != currency && page[c]! > 0),
          isEmpty,
          reason: 'the space owes in its own currency only',
        );
        expect(f.currency, currency);
        expect(f.value, page[currency] ?? 0);
        if (const {'ws-1', 'ws-3', 'ws-4'}.contains(id)) {
          expect(f.value, greaterThan(0), reason: '$name has late invoices');
        }
      });

      test('operating costs in $name: the purchases page', () async {
        final (container, workspace) = await _open(fixture, id);
        final month = _lastMonth(fixture.seededAt);
        final listed = await container.read(purchasesProvider(id).future);
        // Each document the page lists, opened as the page opens it; its
        // operating lines at their net plus the tax not recovered (the
        // whole tax while the recoverable share is unknown, the gross when
        // no tax is stated), a credit note subtracting; by currency.
        final byCurrency = <String, int>{};
        for (final s in listed) {
          final key = (workspaceId: id, purchaseId: s.id);
          final keep = container.listen(purchaseDetailProvider(key), (_, _) {});
          addTearDown(keep.close);
          final d = await container.read(purchaseDetailProvider(key).future);
          final dated = s.originalDate ?? s.receivedOn;
          if (s.state != PurchaseState.approved ||
              dated == null ||
              yearMonth(dated.year, dated.month) != month) {
            continue;
          }
          for (final l in d.lines) {
            if (l.recognitionKind != 'operating') continue;
            final net = l.netCents;
            final tax = l.taxCents ?? 0;
            final cost = net == null
                ? l.grossCents
                : net + tax - (l.recoverableTaxCents ?? 0);
            byCurrency[s.currency] =
                (byCurrency[s.currency] ?? 0) +
                (s.kind == PurchaseKind.creditNote ? -cost : cost);
          }
        }
        final k = await container
            .read(costKpiRepositoryProvider)
            .summary(id, fromMonth: month, toMonth: month);
        expect(k.currency, workspace.currencyCode);
        expect(byCurrency.keys.where((c) => c != k.currency), isEmpty);
        expect(k.quality, isNot(contains(KpiQuality.unavailable)));
        expect(k.operatingCostsMinor, byCurrency[k.currency] ?? 0);
        if (id == 'ws-1' || id == 'ws-3' || id == 'ws-4') {
          expect(
            k.operatingCostsMinor,
            greaterThan(0),
            reason: '$name classifies its bills: last month cost something',
          );
        }
      });

      // #3794 — this month, and the three months before it, where every
      // occurrence of the lease and the studio is matched by its bill.
      for (final (window, back, months) in [
        ('this month', 0, 1),
        ('the three months before', 3, 3),
      ]) {
        test(
          'leases still expected in $name over $window: the lease, '
          'rooms and scheduled expenses pages',
          () async {
            final (container, _) = await _open(fixture, id);
            final now = fixture.seededAt;
            final from = DateTime(now.year, now.month - back);
            final to = DateTime(now.year, now.month - back + months - 1);
            final features = container.read(enabledFeaturesSyncProvider);
            final k = await container
                .read(costKpiRepositoryProvider)
                .summary(
                  id,
                  fromMonth: yearMonth(from.year, from.month),
                  toMonth: yearMonth(to.year, to.month),
                );
            if (!features.contains(WorkspaceFeature.premisesLease) &&
                !features.contains(WorkspaceFeature.externalRooms)) {
              // No lease or room in use here: the rule answers unknown.
              expect(k.unbilledMinor, isNull);
              return;
            }
            final expected = await _stillExpected(container, id, from, months);
            expect(k.unbilledMinor, expected);
            if (back == 0 && (id == 'ws-1' || id == 'ws-4')) {
              expect(expected, greaterThan(0), reason: '$name holds a lease');
            }
            if (back > 0 && id == 'ws-1') {
              expect(
                expected,
                0,
                reason: 'every past occurrence is matched by its bill',
              );
            }
          },
        );
      }

      test(
        'pending actions in $name: the requests and the members lists',
        () async {
          final (container, _) = await _open(fixture, id);
          final keep = container.listen(myMemberProvider, (_, _) {});
          addTearDown(keep.close);
          await container.read(myMemberProvider.future);
          final events = container.listen(eventsProvider, (_, _) {});
          addTearDown(events.close);
          final requests = await container.read(eventsProvider.future);
          final members = await container.read(workspaceMembersProvider.future);
          final listed =
              requests.where((e) => e.status == EventStatus.pending).length +
              members.where((m) => m.status == MemberStatus.pending).length;
          final month = yearMonth(
            fixture.seededAt.year,
            fixture.seededAt.month,
          );
          final f = await container
              .read(overviewKpiRepositoryProvider)
              .figure(
                id,
                'operations.pending_actions_current',
                fromMonth: month,
                toMonth: month,
              );
          expect(f.value, listed);
        },
      );
    }
  });

  group('the first business classifies what it buys (#3794)', () {
    /// The page's approved documents of [month] with their lines, as the
    /// purchases page lists and opens them.
    Future<List<PurchaseDetail>> approvedIn(
      ProviderContainer container,
      String month,
    ) async => [
      for (final s in await container.read(purchasesProvider('ws-1').future))
        if (s.state == PurchaseState.approved &&
            switch (s.originalDate ?? s.receivedOn) {
              final d? => yearMonth(d.year, d.month) == month,
              null => false,
            })
          await container
              .read(purchaseRepositoryProvider)
              .fetchDetail('ws-1', s.id),
    ];

    int cost(PurchaseLine l) => switch (l.netCents) {
      null => l.grossCents,
      final net => net + (l.taxCents ?? 0) - (l.recoverableTaxCents ?? 0),
    };

    String monthsBack(int back) {
      final m = DateTime(fixture.seededAt.year, fixture.seededAt.month - back);
      return yearMonth(m.year, m.month);
    }

    test('this month: operating costs, acquisitions and contribution are '
        'figures, each what its page lists', () async {
      final (container, _) = await _open(fixture, 'ws-1');
      final month = monthsBack(0);
      final docs = await approvedIn(container, month);
      final capitalised = {
        for (final a in await container
            .read(workspaceAssetRepositoryProvider)
            .fetchAssets('ws-1'))
          if (a.decision == AssetDecision.capitalise)
            '${a.purchaseId}#${a.lineNo}',
      };
      var operating = 0, acquisitions = 0;
      for (final d in docs) {
        expect(d.summary.currency, 'EUR', reason: 'Pézenas buys in euros');
        final sign = d.summary.kind == PurchaseKind.creditNote ? -1 : 1;
        for (final l in d.lines) {
          if (l.recognitionKind == 'operating') operating += sign * cost(l);
          if (l.recognitionKind == 'asset' &&
              capitalised.contains('${d.summary.id}#${l.lineNo}')) {
            acquisitions += sign * cost(l);
          }
        }
      }
      final k = await container
          .read(costKpiRepositoryProvider)
          .summary('ws-1', fromMonth: month, toMonth: month);
      expect(k.operatingCostsMinor, operating);
      expect(k.operatingCostsMinor, greaterThan(0));
      expect(k.acquisitionsMinor, acquisitions);
      expect(k.acquisitionsMinor, greaterThan(0));
      expect(k.contributionMinor, k.netSalesMinor! - k.operatingCostsMinor!);
      // the sales are the invoices for the month, those for no month and the credit notes issued in it, and what the
      // till sold in it, net
      final money = fixture.space(DemoSpaceKey.home).money;
      final invoiced = [
        for (final i in money.invoices)
          if (!i.isVoided && i.kind != InvoiceKind.settlement)
            if (((i.creditOfInvoiceId == null ? i.period : null) ?? yearMonth(i.issuedOn.year, i.issuedOn.month)) == month)
              i.netCents,
      ].fold<int>(0, (a, net) => a + net);
      final till = [
        for (final r in money.till()!.soldNet)
          if (yearMonth(r.day.year, r.day.month) == month) r.goods + r.services,
      ].fold<int>(0, (a, net) => a + net);
      expect(k.tillCounted, isTrue);
      expect(k.tillNetSalesMinor, till);
      expect(k.netSalesMinor, invoiced + till);
      expect(k.contributionMinor, isNot(0));
      // The month under way is not closed: no confirmed book values cover
      // it, and the analysis says so.
      expect(k.bookDepreciationMinor, isNull);
      expect(k.reasons, contains('book_coverage_incomplete'));
    });

    test('last month: the depreciation is the confirmed book values of the '
        'month', () async {
      final (container, _) = await _open(fixture, 'ws-1');
      final month = monthsBack(1);
      final books = container.read(assetValuationRepositoryProvider);
      var depreciation = 0;
      for (final b in await books.fetchBatches('ws-1')) {
        if (b.status != ValuationStatus.confirmed ||
            yearMonth(b.periodFrom.year, b.periodFrom.month) != month) {
          continue;
        }
        for (final r in await books.fetchRows('ws-1', b.id)) {
          depreciation += r.depreciationMinor!;
        }
      }
      final k = await container
          .read(costKpiRepositoryProvider)
          .summary('ws-1', fromMonth: month, toMonth: month);
      expect(depreciation, greaterThan(0));
      expect(k.bookDepreciationMinor, depreciation);
      expect(k.afterDepreciationMinor, k.contributionMinor! - depreciation);
    });

    test('no cost figure is zero while the purchases page lists approved '
        'bills of the month', () async {
      final (container, _) = await _open(fixture, 'ws-1');
      for (var back = 0; back < 12; back++) {
        final month = monthsBack(back);
        final docs = await approvedIn(container, month);
        final k = await container
            .read(costKpiRepositoryProvider)
            .summary('ws-1', fromMonth: month, toMonth: month);
        if (docs.any((d) => d.lines.any((l) => l.recognitionKind == 'operating'))) {
          expect(k.operatingCostsMinor, isNot(0), reason: month);
        }
        expect(
          docs.expand((d) => d.lines).where(
            (l) => l.recognitionKind == 'unresolved',
          ),
          isEmpty,
          reason: 'every approved line of $month is classified',
        );
      }
    });
  });

  group('each business reads its own records (#3797)', () {
    test('no two businesses list the same purchase, lease or asset, and a '
        'read for another business finds none of them', () async {
      final ids = <String, Set<String>>{};
      for (final (_, id) in _spaces) {
        final (container, _) = await _open(fixture, id);
        ids[id] = await _recordIds(container, id);
        final purchases = container.read(purchaseRepositoryProvider);
        for (final (_, other) in _spaces) {
          if (other == id) continue;
          expect(
            await purchases.fetchPurchases(other),
            isEmpty,
            reason: 'a read of $id\'s purchases for $other',
          );
        }
      }
      for (final (a, x) in _spaces) {
        for (final (b, y) in _spaces) {
          if (x.compareTo(y) >= 0) continue;
          expect(
            ids[x]!.intersection(ids[y]!),
            isEmpty,
            reason: '$a and $b share records',
          );
        }
      }
      expect(ids['ws-1'], isNotEmpty);
      expect(ids['ws-2'], isEmpty, reason: 'Leipzig has bought nothing yet');
    });

    test('Leipzig\'s cost analyses read its own purchases: none', () async {
      final (container, _) = await _open(fixture, 'ws-2');
      final month = yearMonth(fixture.seededAt.year, fixture.seededAt.month);
      final k = await container
          .read(costKpiRepositoryProvider)
          .summary('ws-2', fromMonth: month, toMonth: month);
      expect(k.operatingCostsMinor, 0);
      expect(k.unresolvedLines, 0);
      expect(await container.read(purchasesProvider('ws-2').future), isEmpty);
    });
  });

  test('the month is each business\'s own: at the first hour of a month in '
      'UTC, New York still answers for the month before (#3797)', () async {
    final clock = DemoFixture.build(now: DateTime.utc(2026, 6, 1, 0, 30));
    const may = '2026-05';
    Future<(CostSummaryKpi, OverviewFigure)> read(String id) async {
      final (container, _) = await _open(clock, id);
      return (
        await container
            .read(costKpiRepositoryProvider)
            .summary(id, fromMonth: may, toMonth: may),
        await container
            .read(overviewKpiRepositoryProvider)
            .figure(
              id,
              'people.active_memberships_current',
              fromMonth: may,
              toMonth: may,
            ),
      );
    }

    // 20:30 on 31 May in New York: May is not over, and it is the month the
    // current figures belong to.
    final (nyCosts, nyPeople) = await read('ws-4');
    expect(nyCosts.reasons, contains('period_not_over'));
    expect(nyPeople.quality, isNot(contains(KpiQuality.notRecorded)));
    // 02:30 on 1 June in Pézenas: May is over.
    final (homeCosts, homePeople) = await read('ws-1');
    expect(homeCosts.reasons, isNot(contains('period_not_over')));
    expect(homePeople.quality, contains(KpiQuality.notRecorded));
  });

  test("Studio Brighton: how full a week was, from the rosters its class pages show", () async {
    final visit = DemoFixture.build()..revealStudio();
    final (container, _) = await _open(visit, demoStudioSpaceId);
    Future<SessionKpiFigures> held(BiGrain grain, String at) async {
      final read = biModuleResultProvider(
        demoStudioSpaceId,
        fillRateKpiId,
        BiQueryContext(grain: grain, period: BiPeriodRef.fixed(BiPeriod.parse(grain, at)!)),
      );
      container.listen(read, (_, _) {});
      final result = await container.read(read.future);
      return (result.total.current.detail! as SessionMeasure).figures!;
    }

    // Monday 27 April to Friday 1 May: 12 + 8 + 12 + 8 + 12 = 52 places. 8 + 6 + 5 + 7 + 3 = 29 came, everybody who had
    // a place. On Friday one person cancelled late and nobody took the place: 29 + 1 = 30 taken, 57.7 %.
    final week = await held(BiGrain.week, '2026-W18');
    ({int numerator, int denominator}) of(String id) => week.amounts[id]!;
    expect(week.sessions, 5);
    expect(of(fillRateKpiId), (numerator: 30, denominator: 52));
    expect(of(attendanceKpiId), (numerator: 29, denominator: 29));
    expect(week.countOf(noShowsKpiId), 0);
    expect(week.countOf(lateCancellationsKpiId), 1);
    expect(week.countOf(waitingLengthKpiId), 0);

    // A whole year against the lists behind it: the places on the rosters, and who waited in vain.
    final year = await held(BiGrain.year, '2025');
    final roster = container.read(sessionRosterPortProvider) as DemoSessionRoster;
    final of2025 = [
      for (final s in roster.sessions)
        if (WorkspaceTime.dateOf(s.startsAt).year == 2025) s,
    ];
    final waits = demoStudioHistoryOf(visit.space(DemoSpaceKey.studio).money)!.waits;
    expect(year.sessions, of2025.length);
    expect(year.amounts[fillRateKpiId]!.denominator, of2025.fold<int>(0, (n, s) => n + s.capacity));
    expect(
      year.amounts[attendanceKpiId]!.numerator,
      of2025.fold<int>(0, (n, s) => n + s.places.where((p) => p.state == RosterPlaceState.attended).length),
    );
    final inVain = waits.where((w) => !w.placed && w.held.day.year == 2025).length;
    expect(inVain, isPositive);
    expect(year.countOf(waitingLengthKpiId), inVain);
  });

  group('Studio Brighton: the money of its classes', () {
    late DemoFixture visit;
    late ProviderContainer container;
    setUp(() async {
      visit = DemoFixture.build()
        ..revealStudio()
        ..becomePersona(DemoPersona.owner);
      (container, _) = await _open(visit, demoStudioSpaceId);
    });

    /// What the page of the figure [id] reads for [at], narrowed to [filter].
    Future<BiResult> read(String id, BiGrain grain, String at, {BiFigureFilter? filter}) {
      final asked = biModuleResultProvider(
        demoStudioSpaceId,
        id,
        BiQueryContext(
          grain: grain,
          period: BiPeriodRef.fixed(BiPeriod.parse(grain, at)!),
          filter: filter,
        ),
      );
      container.listen(asked, (_, _) {});
      return container.read(asked.future);
    }

    DemoStudioHistory years() => demoStudioHistoryOf(visit.space(DemoSpaceKey.studio).money)!;

    test('a year reads as its invoices, its payments and the shares of the sales that paid for its classes', () async {
      final facts = years();
      Future<int?> of(String id) async => (await read(id, BiGrain.year, '2025')).total.current.value(KpiAggregation.sum)?.toInt();
      final invoiced = [for (final i in facts.invoices) if (i.issuedOn.year == 2025) i.totalMinor];
      final received = [for (final i in facts.invoices) if (i.paidOn?.year == 2025) i.totalMinor];
      final held = {for (final c in facts.classes) c.id: c.day.year};
      final worth = [for (final s in demoStudioSalesShared(facts).shares) if (held[s.classId] == 2025) s.minor];
      int sum(List<int> all) => all.fold(0, (a, b) => a + b);
      expect(sum(invoiced), isPositive);
      expect(await of(salesInvoicedKpiId), sum(invoiced));
      expect(await of(salesReceivedKpiId), sum(received));
      expect(await of(sessionsValueKpiId), sum(worth));
    });

    test("the class Emil gave in Dalia's place is his in the timetable, in how full it was and in its worth", () async {
      final facts = years();
      final his = demoStudioStandIn(facts)!;
      final roster = container.read(sessionRosterPortProvider) as DemoSessionRoster;
      expect(roster.sessions.singleWhere((s) => s.sessionId == his.id).practitioner, 'Emil Brandt');
      final month = yearMonth(his.day.year, his.day.month);
      final places = [for (final b in facts.bookings) if (b.held.id == his.id && !b.outcome.isCancelled) b];
      expect(places.length, greaterThanOrEqualTo(5), reason: 'fewer would be withheld');
      const filter = (by: biTeacherDimension, value: demoStudioEmilId);
      final full = await read(fillRateKpiId, BiGrain.month, month, filter: filter);
      expect((full.total.current.detail! as SessionMeasure).figures!.sessions, 1);
      final worth = await read(sessionsValueKpiId, BiGrain.month, month, filter: filter);
      expect(worth.total.current.value(KpiAggregation.sum), demoStudioClassWorth(facts, his.id).minor);
    });

    test("the fee of the class Emil gave stands once beside its worth on the page, and is his statement's", () async {
      final facts = years();
      final his = demoStudioStandIn(facts)!;
      final rows = await container.read(sessionRowsProvider((
        workspaceId: demoStudioSpaceId,
        metricId: sessionsValueKpiId,
        period: BiPeriod.parse(BiGrain.month, yearMonth(his.day.year, his.day.month))!,
        filter: (by: biTeacherDimension, value: demoStudioEmilId),
        currency: 'GBP',
      )).future);
      final line = demoStudioFees(facts).statements.single.lines.singleWhere((l) => l.sessionId == his.id);
      expect(rows.fees, {rows.rows.lastIndexWhere((r) => r.sessionId == his.id): (minor: line.feeMinor, currency: 'GBP')});
      expect(rows.rows.cast<SessionSaleRow>().fold(0, (n, r) => n + r.amountMinor), line.worthMinor);
    });

    test('a pass sold at the desk is invoiced that day, received when it is paid and worth nothing yet', () async {
      final money = visit.space(DemoSpaceKey.studio).money;
      List<DemoSaleFact> now() => demoSaleFactsOf(money, const {}, now: visit.seededAt);
      final before = now().length;
      final id = await issueDemoPassInvoice(
        money,
        demoStudioSpaceId,
        requestId: 'sold-now',
        holderId: demoBrightonCustomerId,
        sold: (name: 'Ten classes', priceMinor: 12000, currency: 'GBP', serviceId: ''),
      );
      expect(now().length, before, reason: 'an invoice nobody says is for classes is not one of theirs');
      noteDemoPassSale(money, id, counted: true);
      final sold = now().where((f) => f.sale == id).single;
      expect((sold.metricId, sold.minor, sold.kind, sold.classId), (salesInvoicedKpiId, 12000, SessionSaleKind.pass, null));
    });

    test('the rows of each amount add up to it, page after page', () async {
      const from = '2025';
      for (final id in [salesInvoicedKpiId, salesReceivedKpiId, sessionsValueKpiId]) {
        final figure = await read(id, BiGrain.year, from);
        final asked = sessionRowsProvider((
          workspaceId: demoStudioSpaceId,
          metricId: id,
          period: BiPeriod.parse(BiGrain.year, from)!,
          filter: null,
          currency: 'GBP',
        ));
        container.listen(asked, (_, _) {});
        var rows = await container.read(asked.future);
        expect(rows.next, isNotNull, reason: 'a year of $id is more than one page');
        while (rows.next != null) {
          await container.read(asked.notifier).more();
          rows = container.read(asked).value!;
          expect(rows.failure, isNull);
        }
        expect(rows.rows.cast<SessionSaleRow>().fold(0, (sum, r) => sum + r.amountMinor), figure.total.current.value(KpiAggregation.sum));
      }
    });

    test('the day of ten people: 80.00 received, 69.00 from earlier sales, worth 149.00, and the fee is a line of its own', () {
      // Tuesday 7 April 2026: four places at 20.00 paid that day, three uses of passes of 230.00 for ten and three of
      // passes given freely, all six from March. Emil stood in: no massage of his is on a Tuesday.
      final day = DateTime(2026, 4, 7), march = DateTime(2026, 3, 2);
      final held = DemoStudioHeldClass(
        id: 'ten-people', entryId: 'entry', serviceId: demoStudioPilatesMatId, day: day, startMinute: 12 * 60,
        minutes: 60, places: 12,
      );
      DemoStudioSale sold(int n, int minor, {int? sessions}) => DemoStudioSale(
        id: 'sale-$n', customerId: 'person-$n', kind: sessions == null ? DemoStudioSaleKind.single : DemoStudioSaleKind.pass,
        day: sessions == null ? day : march, validUntil: DateTime(2026, 6), priceMinor: minor,
        serviceId: sessions == null ? held.serviceId : null, sessions: sessions,
      );
      final sales = [
        for (var n = 5; n <= 7; n++) sold(n, 23000, sessions: 10),
        for (var n = 8; n <= 10; n++) sold(n, 0, sessions: 5),
        for (var n = 1; n <= 4; n++) sold(n, 2000),
      ];
      final facts = DemoStudioHistory(
        today: DateTime(2026, 5, 2),
        customers: [for (var n = 1; n <= 10; n++) (id: 'person-$n', name: 'Person $n', joined: march, left: null)],
        classes: [held],
        bookings: [
          for (final s in sales)
            DemoStudioBooking(
              held: held, customerId: s.customerId, booked: (day: s.day, minute: 540), placed: (day: s.day, minute: 540),
              outcome: DemoStudioOutcome.came, paidBy: s,
            ),
        ],
        waits: const [],
        sales: sales,
        invoices: demoStudioInvoicesOf(sales, {for (final s in sales) s: s.day}),
      );
      // its books hold these sales alone
      final money = visit.space(DemoSpaceKey.studio).money..invoices.clear();
      seedStudioHistoryMoney(money, facts);
      final start = DateTime.utc(2026, 4, 7, 11), now = DateTime.utc(2026, 5, 2);
      final classes = {
        held.id: DemoCountedClass(
          id: held.id, service: (id: held.serviceId, name: 'Pilates Mat'), room: 'Studio A', startsAt: start,
          endsAt: start.add(const Duration(hours: 1)), teachers: const [(id: demoStudioEmilId, name: 'Emil Brandt')],
          offered: 12, came: 10, notCome: 0, attendanceOpen: 0, cancelledLate: 0, waiting: 0,
          people: {for (final s in sales) s.customerId},
        ),
      };
      final kept = demoStudioFees(facts);
      final question = DemoSalesQuestion(
        facts: demoSaleFactsOf(money, classes, now: now), classes: classes, from: DateTime.utc(2026, 4, 6, 23),
        to: DateTime.utc(2026, 4, 7, 23), query: const SessionKpiQuery(), now: now, timezone: 'Europe/London',
        feeOf: (id) => feeOfClass(demoStudioFeeBooks(facts), kept.rules, kept.statements, id),
      );
      final answer = question.answer().currencies.single;
      expect(answer.whole, (invoiced: 8000, received: 8000, value: 14900));
      final rows = question.saleRows(sessionsValueKpiId, after: 0, people: true).rows.cast<SessionSaleRow>();
      int of(SessionSaleKind kind) => rows.where((r) => r.kind == kind).fold(0, (n, r) => n + r.amountMinor);
      expect((rows.length, of(SessionSaleKind.place), of(SessionSaleKind.pass)), (10, 8000, 6900));
      // 60 % of 149.00 is 89.40, once: a line of his statement, and the worth beside it stays whole
      final fee = kept.statements.single.lines.where((l) => l.sessionId == held.id).single;
      expect((fee.worthMinor, fee.feeMinor), (14900, 8940));
      // the page of the worth names it once, behind the last of the ten places
      final counted = question.heldRows(after: 0, people: true).rows.cast<SessionHeldRow>();
      expect(feesAfterRows(rows, counted), {9: (minor: 8940, currency: 'GBP')});
      expect((question.heldRows(after: 0, people: false).rows.single as SessionHeldRow).fee, isNull);
      expect(question.answer().currencies.single.whole.value, 14900);
    });
  });
}
