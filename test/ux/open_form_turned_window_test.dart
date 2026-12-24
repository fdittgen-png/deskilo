// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A form, task or dialog that is open while the window goes from 800 by 1280 to
// 1280 by 800: the page that opened it is built anew beneath, and the form goes
// on with what was entered.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/features/editor/presentation/screens/editor_screen.dart';
import 'package:deskilo/features/money/application/accounting_export_source.dart';
import 'package:deskilo/features/money/application/generic_journal_export.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/application/till_drawer_commands.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/domain/till_offline_queue.dart';
import 'package:deskilo/features/money/presentation/accounting_export_run.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_customer_actions.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/presentation/screens/money_online_payment.dart';
import 'package:deskilo/features/money/presentation/till_drawer/close_sheet.dart';
import 'package:deskilo/features/money/presentation/till_drawer/till_drawer_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_customer_opener.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/reservations/domain/reservation_repository.dart';
import 'package:deskilo/features/reservations/domain/series_preview.dart';
import 'package:deskilo/features/reservations/presentation/seat_tap/seat_action_scope.dart';
import 'package:deskilo/features/reservations/presentation/seat_tap/seat_booking_sheet.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_queries.dart';
import 'package:deskilo/features/stock/presentation/stock_item_add.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show cashValuesOf;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/money/support/seeded_export_year.dart';
import '../helpers/fake_floor_plan_repository.dart';
import '../helpers/mock_providers.dart';
import '../helpers/offline_store_faults.dart';
import '../helpers/record_row_action.dart';
import '../helpers/test_workspace_context.dart';
import '../helpers/turned_window.dart';

final _en = AppLocalizationsEn();

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await pumpFrames(tester);
}

/// Takes the sales kept offline into [drawer].
class _TillServer implements TillOfflinePort {
  _TillServer(this.drawer);

  final DemoTillDrawer drawer;
  int sent = 0;

  @override
  Future<OfflineSyncAnswer> sync(
    String workspaceId, {
    required String sessionId,
    required DateTime offlineSince,
    required List<OfflineSale> sales,
    required int minorDigits,
  }) async {
    for (final s in sales) {
      sent++;
      drawer.recordOfflineSale(sessionId, cashMinor: s.totalMinor, accepted: true, number: 'R-${s.seq}');
    }
    return OfflineSyncAnswer(
      results: [
        for (final s in sales)
          OfflineSaleResult(seq: s.seq, requestId: s.requestId, accepted: true, reason: '', number: 'R-${s.seq}', replayed: false),
      ],
      gaps: const [],
    );
  }

  @override
  Future<OfflineList> list(String workspaceId, {required String sessionId}) async => const OfflineList(sales: [], gaps: []);
}

/// Counts what is matched.
class _Money extends DemoMoney {
  final List<String> matched = [];

  @override
  DemoInvoiceCommands get invoiceCommands => _commands;
  late final _commands = _MatchCommands(this);
}

class _MatchCommands extends DemoInvoiceCommands {
  _MatchCommands(this._money) : super(_money);

  final _Money _money;

  @override
  Future<void> matchInvoice({
    required String invoiceId,
    required String paymentLedgerId,
    required MatchResolution resolution,
    String note = '',
    int? amountCents,
  }) async => _money.matched.add('$invoiceId<-$paymentLedgerId');
}

/// A page whose button starts an online payment.
class _PayPage extends ConsumerStatefulWidget {
  const _PayPage();

  @override
  ConsumerState<_PayPage> createState() => _PayPageState();
}

class _PayPageState extends ConsumerState<_PayPage> {
  @override
  Widget build(BuildContext context) {
    ref
      ..watch(currentWorkspaceProvider)
      ..watch(myMemberProvider);
    return Scaffold(
      body: TextButton(
        key: const ValueKey('open-form'),
        onPressed: () => MoneyOnlinePayment(this, ref).pay(1200, '2026-05'),
        child: const Text('pay'),
      ),
    );
  }
}

/// A journal that waits for the business's own book.
class _NoBook implements AccountingExportSource {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.memberName == #check ? Future<GenericJournal>.value(const JournalNeedsLocalBook()) : super.noSuchMethod(invocation);
}

/// A business without a service that could become an item.
class _NoServices implements StockQueries {
  @override
  Future<List<StockItem>> unstocked(String workspaceId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The stock settings, which this test never opens.
class _NoSettings implements StockConfigCommands {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Keeps what a repeat asked for.
class _Previews implements SeriesPreviewer {
  final List<SeriesAsk> asked = [];

  @override
  Future<SeriesResult> preview(SeriesAsk ask) async {
    asked.add(ask);
    return SeriesResult(seriesId: '', booked: [ask.firstStart], skipped: const []);
  }
}

void main() {
  testWidgets('a till counted by coins and notes: the unsent sale is sent and the count closes it', (tester) async {
    final drawer = DemoTillDrawer()..canSeeFinances = () => true;
    await drawer.openSession('ws-1', requestId: 'seed', tillId: 'demo-till-front', floatMinor: 5000);
    var n = 0;
    final store = FaultyOfflineStore();
    final queue = TillOfflineQueue(store: store, newRequestId: () => 'seed-${++n}');
    await queue.cachePrices(const [OfflinePrice(itemId: 'cake', name: 'Cake', unit: 'piece', grossMinor: 1000)]);
    await queue.goOffline(sessionId: 'demo-session-1', now: DateTime.utc(2026, 12, 12, 9));
    await queue.record(
      basket: const [OfflineBasketLine(itemId: 'cake', quantity: '1')],
      cashGivenMinor: 1000,
      now: DateTime.utc(2026, 12, 12, 9),
    );
    final server = _TillServer(drawer);
    final twenty = cashValuesOf('EUR').indexOf(2000);
    await throughATurnedWindow(
      tester,
      page: const TillDrawerScreen(workspaceId: 'ws-1', currency: 'EUR', canManage: false),
      overrides: [
        tillDrawerPortProvider.overrideWithValue(drawer),
        drawerSettingsProvider.overrideWith(
          (ref) => const DrawerSettings(blindCount: false, byDenomination: true, paidOutLimitMinor: 0),
        ),
        tillOfflineEnabledProvider.overrideWithValue(true),
        tillOfflinePortProvider.overrideWithValue(server),
        tillOfflineStoreFactoryProvider.overrideWithValue((_, _) => store),
      ],
      press: () => _tap(tester, 'drawer-close-demo-till-front'),
      entered: () => tester.enterText(_key('drawer-denom-count-$twenty'), '3'),
      saved: () async {
        await _tap(tester, 'drawer-close-send');
        await _tap(tester, 'drawer-close-submit');
      },
    );
    expect(server.sent, 1);
    // the page laid its cards out anew: the figures of the close still come up
    expect(_key('drawer-closed-counts'), findsOneWidget);
    final day = await drawer.closeDay('ws-1', requestId: 'day', businessDate: '2026-12-12');
    expect((day.sessions.single.expectedMinor, day.sessions.single.countedMinor), (6000, 6000));
  });

  testWidgets('a till counted by coins and notes gives its close back to the page that asked', (tester) async {
    final drawer = DemoTillDrawer()..canSeeFinances = () => true;
    final opened = await drawer.openSession('ws-1', requestId: 'seed', tillId: 'demo-till-front', floatMinor: 5000);
    final values = cashValuesOf('EUR');
    DrawerClosed? closed;
    await throughATurnedWindow(
      tester,
      overrides: [...standardTestOverrides(), tillDrawerPortProvider.overrideWithValue(drawer)],
      open: (context, ref) async => closed = await showCloseTillSheet(
        context,
        ref.read(tillDrawerCommandsProvider('ws-1')),
        CloseSheetInput(
          session: DrawerSession(id: opened.sessionId, tillId: opened.tillId, floatMinor: 5000, openedByMemberId: 'member-1'),
          tillName: 'Front',
          currency: 'EUR',
          byDenomination: true,
          expected: null,
          values: values,
        ),
      ),
      entered: () => tester.enterText(_key('drawer-denom-count-${values.indexOf(5000)}'), '1'),
      saved: () => _tap(tester, 'drawer-close-submit'),
    );
    expect((closed?.countedMinor, closed?.differenceMinor), (5000, 0));
  });

  group('the record of a billing customer', () {
    const lumi = BillingParty(
      subjectId: 'c-1',
      revision: 2,
      capacity: 'business',
      draft: BillingPartyDraft(
        company: 'Atelier Lumi',
        street: '1 rue du Port',
        postalCode: '34120',
        city: 'Pezenas',
        countryCode: 'FR',
      ),
    );

    Future<void> edit(WidgetTester tester, FakeBillingCustomerRepository customers) => throughATurnedWindow(
      tester,
      overrides: [
        ...standardTestOverrides(),
        billingCustomerRepositoryProvider.overrideWithValue(customers),
      ],
      open: (context, ref) => BillingCustomerFlow(ref, workspaceId: 'ws-1').edit(context, existing: lumi),
      entered: () => tester.enterText(_key('billing-customer-company'), 'Atelier Lumi Nord'),
      saved: () => _tap(tester, 'billing-customer-save'),
    );

    testWidgets('is saved once, with the name typed', (tester) async {
      final customers = FakeBillingCustomerRepository();
      customers.of('ws-1').add(lumi);
      await edit(tester, customers);
      expect(customers.calls.where((c) => c == 'save'), hasLength(1));
      expect(customers.of('ws-1').single.draft.company, 'Atelier Lumi Nord');
      expect(_key('billing-customer-save'), findsNothing);
    });

    testWidgets('changed by someone else is refused in words and stays open', (tester) async {
      final customers = FakeBillingCustomerRepository();
      customers.of('ws-1').add(BillingParty(subjectId: 'c-1', revision: 3, capacity: 'business', draft: lumi.draft));
      await edit(tester, customers);
      expect(find.text(_en.billingCustomerStale), findsOneWidget);
      expect(find.text('Atelier Lumi Nord'), findsOneWidget);
    });
  });

  testWidgets('a payment is matched once from the list of payments to match', (tester) async {
    final money = _Money()
      ..ledger.add(
        LedgerEntry(
          id: 'p1',
          memberId: 'anna',
          kind: LedgerKind.credit,
          category: LedgerCategory.payment,
          amountCents: 12000,
          description: 'Transfer',
          period: '2026-03',
          createdAt: DateTime(2026, 3, 20),
          occurredOn: DateTime(2026, 3, 18),
        ),
      );
    final open = Receivable(
      invoiceId: 'exact',
      customerId: 'anna',
      customerName: 'Anna Alder',
      number: 'INV-exact',
      currency: 'EUR',
      totalMinor: 12000,
      openMinor: 12000,
      issuedOn: DateTime(2026, 5, 5),
      stage: ReceivableStage.open,
    );
    await throughATurnedWindow(
      tester,
      overrides: [
        ...standardTestOverrides(
          money: money,
          auth: FakeAuthRepository.signedIn(),
          workspace: FakeWorkspaceRepository.withWorkspace(),
        ),
        invoicingReceivablesProvider.overrideWithValue([open]),
      ],
      goesDark: true,
      // at its address the page stands in the shell, so the turn builds the page itself anew
      page: const CustomerPaymentsToMatch(customerId: 'anna'),
      press: () async {},
      entered: () async => expect(money.matched, isEmpty),
      saved: () async {
        if (_key('payment-match-pick-p1').evaluate().isNotEmpty) await _tap(tester, 'payment-match-pick-p1');
        await _tap(tester, 'payment-match-p1-exact');
      },
    );
    expect(money.matched, ['exact<-p1']);
  });

  testWidgets('the diagnostics of online payments still lead to their settings', (tester) async {
    await throughATurnedWindow(
      tester,
      page: const _PayPage(),
      overrides: [
        ...standardTestOverrides(
          auth: FakeAuthRepository.signedIn(),
          workspace: FakeWorkspaceRepository.withWorkspace(),
          money: DemoMoney()
            ..paymentProviders = []
            ..paymentMissing = const {
              'paypal': ['PAYPAL_CLIENT'],
            },
        ),
        testReadyWorkspaceContext(),
      ],
      entered: () async => expect(find.textContaining('PAYPAL_CLIENT'), findsOneWidget),
      saved: () => _tap(tester, 'pay-config-open'),
    );
    expect(find.text('at /payment-config'), findsOneWidget);
  });

  testWidgets('an export that needs the business\'s own book still leads to that step', (tester) async {
    final fix = find.byWidgetPredicate((w) => w.key.toString().contains('accounting-export-fix-'));
    await throughATurnedWindow(
      tester,
      overrides: [
        ...standardTestOverrides(auth: FakeAuthRepository.signedIn(), workspace: FakeWorkspaceRepository.withWorkspace()),
        testReadyWorkspaceContext(),
        // the page of the books opens only with the finances on
        enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.moneyTab, WorkspaceFeature.accountingBook}),
        bookProfilesProvider.overrideWith((ref) async => const []),
        accountingExportSourceProvider.overrideWithValue(_NoBook()),
      ],
      open: (context, ref) =>
          AccountingExportRun(context, ref, [SeededExportYear.acceptanceInvoices.first], label: 'Export').start(),
      entered: () async => expect(fix, findsWidgets),
      saved: () async {
        await tester.ensureVisible(fix.first);
        await tester.tap(fix.first);
      },
    );
    expect(find.textContaining('step=keeper'), findsOneWidget);
  });

  testWidgets('adding a stock item without a service still leads to the services', (tester) async {
    await throughATurnedWindow(
      tester,
      overrides: [
        ...standardTestOverrides(),
        stockQueriesProvider.overrideWithValue(_NoServices()),
        stockConfigCommandsProvider.overrideWithValue(_NoSettings()),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewStock, WorkspacePermission.manageStock}),
      ],
      open: (context, ref) => StockItemAdd(ref).run(context, 'ws-1'),
      entered: () async => expect(_key('stock-item-add-none'), findsOneWidget),
      saved: () => _tap(tester, 'stock-item-add-services'),
    );
    expect(find.text('at /services'), findsOneWidget);
  });

  testWidgets('the question before a level is deleted stays and can be answered', (tester) async {
    final plans = FakeFloorPlanRepository();
    await plans.createLevel('ws-1', 'Doomed floor', 0);
    await throughATurnedWindow(
      tester,
      page: const EditorScreen(),
      goesDark: true,
      overrides: standardTestOverrides(floorPlan: plans),
      press: () => tapRowAction(tester, 'editor-level', 'delete', plans.levels.single.id),
      entered: () async => expect(_key('editor-delete-confirm'), findsOneWidget),
      saved: () => _tap(tester, 'editor-delete-confirm'),
    );
    expect(_key('editor-delete-confirm'), findsNothing);
  });

  testWidgets('a repeat chosen while booking a seat is previewed', (tester) async {
    final previews = _Previews();
    final day = DateTime(kTestNow.year, kTestNow.month, kTestNow.day + 1);
    await throughATurnedWindow(
      tester,
      overrides: [
        ...standardTestOverrides(auth: FakeAuthRepository.signedIn(), workspace: FakeWorkspaceRepository.withWorkspace()),
        testReadyWorkspaceContext(),
        enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.seriesBooking}),
        seriesPreviewerProvider.overrideWithValue(previews),
      ],
      open: (context, ref) => openSeatBookingSheet(
        SeatActionScope(context: context, ref: ref, granularity: BookingGranularity.hours, isLive: false, windowIsNow: false),
        (
          plan: null,
          seat: const Seat(
            id: 'seat-1',
            workspaceId: 'ws-1',
            deskId: 'desk-1',
            name: 'S1',
            x: 0,
            y: 0,
            orientation: SeatOrientation.n,
            chair: '',
            amenities: <String>[],
          ),
          reservations: const [],
          window: (start: day.add(const Duration(hours: 10)), end: day.add(const Duration(hours: 14))),
        ),
      ),
      entered: () => _tap(tester, 'booking-more-options'),
      saved: () async {
        await _tap(tester, 'booking-repeat');
        await tester.tap(find.text('Weekly').last);
        await pumpFrames(tester);
        expect(previews.asked.map((a) => a.seatId).toSet(), {'seat-1'});
        await _tap(tester, 'booking-confirm');
      },
    );
    expect(_key('booking-confirm'), findsNothing);
  });
}
