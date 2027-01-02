// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the lists of the orders and the quotes are read a part at a time: what is asked, an answer that was overtaken, a next part that
// failed, and the place a person keeps when something changes elsewhere. Then the two pages with 300 orders, to the last one.
import 'dart:async';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/parties/joined_records.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/ui/kit/records_table.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/sales_list_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1';
const SalesListKey _list = (workspaceId: _ws, customer: null);
final _en = lookupAppLocalizations(const Locale('en'));
final _now = DateTime.utc(2026, 12, 3, 9);

BillingParty _customer(String id, String company) => BillingParty(subjectId: id, revision: 1, draft: BillingPartyDraft(company: company));

/// The server with [count] confirmed orders, every third of Bo; it can hold an answer back, refuse one, and keep what it was asked.
class _Server extends FakeCustomerOrderRepository {
  _Server(int count) : super(clock: () => _now) {
    for (var i = 1; i <= count; i++) {
      seedConfirmed(_ws, subjectId: i % 3 == 0 ? 'c-bo' : 'c-lumi', lines: const [_hours], orderedOn: _now);
    }
  }

  static const _hours = StandaloneLine(description: 'Hours', quantity: '1', unitCode: 'hour', unitLabel: 'h', unEceCode: 'HUR', unitPrice: '10');

  /// What the next answers wait for, and what they fail with.
  final List<Completer<void>> held = [];
  bool holds = false;
  Exception? fault;

  /// A row shown already that changed meanwhile, so that its place is in the next part now.
  CustomerOrderRow? moved;

  @override
  Future<SalesListPage<CustomerOrderRow>> ordersPage(
    String workspaceId,
    SalesListQuery query, {
    Map<String, Object?>? after,
    int limit = salesListPageSize,
    SalesListKnown known = nothingKnown,
    bool fresh = true,
  }) async {
    final page = await super.ordersPage(workspaceId, query, after: after, limit: limit, known: known, fresh: fresh);
    if (holds) {
      held.add(Completer());
      await held.last.future;
    }
    if (fault case final fault?) throw fault;
    final again = after == null ? null : moved;
    if (again == null) return page;
    return SalesListPage(
      rows: [again, ...page.rows],
      counts: page.counts,
      matched: page.matched,
      totals: page.totals,
      withoutTotal: page.withoutTotal,
      next: page.next,
    );
  }
}

ProviderContainer _over(_Server server, {Map<String, String>? recorded, JoinedRecords joined = JoinedRecords.none}) {
  final names = recorded ?? const {'c-lumi': 'Atelier Lumi', 'c-bo': 'bo & fils'};
  final container = ProviderContainer(overrides: [
    customerOrderRepositoryProvider.overrideWithValue(server),
    recordingPrivacyProvider.overrideWithValue(recorded != null),
    joinedRecordsProvider.overrideWith((ref) async => joined),
    billingCustomersWithOneTimeProvider(_ws).overrideWith((ref) async => [for (final e in names.entries) _customer(e.key, e.value)]),
    currentWorkspaceProvider.overrideWith((ref) async => null),
  ]);
  addTearDown(container.dispose);
  return container;
}

/// Listens to the list as its page does.
SalesListShown<CustomerOrderRow>? Function() _listen(ProviderContainer c, [SalesListKey key = _list]) {
  c
    ..listen(billingCustomersWithOneTimeProvider(_ws), (_, _) {})
    ..listen(joinedRecordsProvider, (_, _) {})
    ..listen(orderListAskingProvider(key), (_, _) {})
    ..listen(customerOrderPagesProvider(key), (_, _) {});
  return () => c.read(customerOrderPagesProvider(key)).value;
}

/// Lets everything that waits for nothing run.
Future<void> _turn() => pumpEventQueue();

void main() {
  test('each thing a person asks goes out as the server knows it', () async {
    final server = _Server(4);
    final c = _over(server);
    _listen(c);
    await _turn();
    final ask = c.read(orderListAskingProvider(_list).notifier);
    Future<Map<String, Object?>> asks(RecordsQuery query) async {
      ask.table(query);
      await _turn();
      return server.pagesAsked.last.query.toWire();
    }

    expect(server.pagesAsked.single.query.toWire(), isEmpty, reason: 'the first view asks nothing: newest first');
    expect(await asks(const RecordsQuery(chip: 'draft')), {'status': 'draft'});
    expect(await asks(const RecordsQuery(chip: 'late')), {'standing': 'late'});
    expect(await asks(const RecordsQuery(chip: 'to-deliver', text: 'bo')), {'standing': 'to-deliver', 'text': 'bo'});
    expect(await asks(const RecordsQuery(sortColumn: 'total')), {'sort': 'total', 'descending': false});
    expect(await asks(const RecordsQuery(sortColumn: 'number', ascending: false)), {'sort': 'number', 'descending': true});
    c.read(orderListTypeProvider.notifier).choose(OrderType.project);
    await _turn();
    expect(server.pagesAsked.last.query.type, 'project');
  });

  test('the orders of a customer are asked with the records joined into theirs, until every customer is shown again', () async {
    final server = _Server(9);
    final c = _over(server, joined: const JoinedRecords({'c-old': 'c-bo'}));
    const key = (workspaceId: _ws, customer: 'c-bo');
    final shown = _listen(c, key);
    await c.read(joinedRecordsProvider.future);
    await _turn();
    expect(server.pagesAsked.last.query.customerIds, unorderedEquals(['c-bo', 'c-old']));
    expect((shown()?.page.matched, shown()?.page.counts['confirmed']), (3, 3));
    c.read(orderListAskingProvider(key).notifier).everyCustomer();
    await _turn();
    expect((server.pagesAsked.last.query.customerIds, shown()?.page.matched), (null, 9));
  });

  test('an answer to a question that is no longer asked is dropped', () async {
    final server = _Server(6);
    final c = _over(server);
    final shown = _listen(c);
    await _turn();
    server.holds = true;
    final ask = c.read(orderListAskingProvider(_list).notifier)..table(const RecordsQuery(text: 'lumi'));
    await _turn();
    expect(shown()?.rows, hasLength(6), reason: 'the rows stay while the answer is under way');
    ask.table(const RecordsQuery(text: 'fils'));
    await _turn();
    server.held[1].complete();
    await _turn();
    expect(shown()?.page.matched, 2);
    server.held[0].complete();
    await _turn();
    expect((shown()?.query.text, shown()?.page.matched), ('fils', 2), reason: 'the slow one came last and is nobody\'s');
  });

  test('a next part that comes after another question is dropped too', () async {
    final server = _Server(120);
    final c = _over(server);
    final shown = _listen(c);
    await _turn();
    server.holds = true;
    unawaited(c.read(customerOrderPagesProvider(_list).notifier).showMore());
    await _turn();
    expect(shown()?.reading, isTrue);
    server.holds = false;
    c.read(orderListAskingProvider(_list).notifier).table(const RecordsQuery(text: 'fils'));
    await _turn();
    server.held.single.complete();
    await _turn();
    expect((shown()?.rows.length, shown()?.query.text), (40, 'fils'));
  });

  test('a next part that failed keeps the rows, and is read when asked again', () async {
    final server = _Server(120);
    final c = _over(server);
    final shown = _listen(c);
    await _turn();
    final walk = c.read(customerOrderPagesProvider(_list).notifier);
    server.fault = TimeoutException('the server took too long');
    await walk.showMore();
    expect((shown()?.rows.length, shown()?.failed, shown()?.page.next == null), (50, true, false));
    server.fault = null;
    await walk.showMore();
    expect((shown()?.rows.length, shown()?.failed), (100, false));
    await walk.showMore();
    await walk.showMore();
    expect((shown()?.rows.length, {for (final r in shown()!.rows) r.id}.length, shown()?.page.next), (120, 120, null));
  });

  test('a row that moved into the next part is not shown twice', () async {
    final server = _Server(120);
    final c = _over(server);
    final shown = _listen(c);
    await _turn();
    server.moved = shown()!.rows[3];
    await c.read(customerOrderPagesProvider(_list).notifier).showMore();
    expect((shown()?.rows.length, {for (final r in shown()!.rows) r.id}.length), (100, 100));
    expect(shown()?.rows[3].id, server.moved?.id, reason: 'it stays where the person saw it');
  });

  test('a change somewhere else reads as many rows again as were shown, with the same question', () async {
    final server = _Server(300);
    final c = _over(server);
    final shown = _listen(c);
    await _turn();
    c.read(orderListAskingProvider(_list).notifier).table(const RecordsQuery(sortColumn: 'number'));
    await _turn();
    final walk = c.read(customerOrderPagesProvider(_list).notifier);
    while (shown()!.rows.length < 250) {
      await walk.showMore();
    }
    server.pagesAsked.clear();
    server.seedConfirmed(_ws, subjectId: 'c-bo', lines: const [_Server._hours], orderedOn: _now);
    c.invalidate(customerOrderPagesProvider);
    await _turn();
    expect((shown()?.rows.length, shown()?.page.matched), (250, 301));
    expect(server.pagesAsked.map((a) => (a.query.sort, a.limit)), [('number', 200), ('number', 50)]);
  });

  test('a refusal and a time limit are faults of the list', () async {
    for (final fault in [const OrderRefusal(OrderRefusalKind.notAllowed), TimeoutException('57014')]) {
      final server = _Server(3)..fault = fault;
      final c = _over(server);
      _listen(c);
      await _turn();
      expect(c.read(customerOrderPagesProvider(_list)).error, same(fault));
    }
  });

  test('while invented names are shown, a typed one asks for the customers who bear it, and a number stays a number', () async {
    final server = _Server(6);
    final c = _over(server, recorded: const {'c-lumi': 'Nova Studio', 'c-bo': 'Casa Verde'});
    final shown = _listen(c);
    await c.read(billingCustomersWithOneTimeProvider(_ws).future);
    final ask = c.read(orderListAskingProvider(_list).notifier)..table(const RecordsQuery(text: 'verde'));
    await _turn();
    expect(server.pagesAsked.last.query.toWire(), {'customer_ids': ['c-bo']});
    expect(shown()?.page.matched, 2);
    ask.table(const RecordsQuery(text: 'ORD-'));
    await _turn();
    expect(server.pagesAsked.last.query.toWire(), {'text': 'ORD-'});
    expect(
      recordedQuestion(const SalesListQuery(text: 'nova', customerIds: ['c-bo']), const {'c-lumi': 'Nova Studio'}).customerIds,
      isEmpty,
      reason: 'the one customer shown bears another name',
    );
  });

  for (final (name, size) in const [('at a desk', Size(1200, 900)), ('on a phone', Size(390, 800))]) {
    group('300 orders $name:', () {
      testWidgets('the last one is reached, and the numbers are those of all from the start', (tester) async {
        final server = await _openPage(tester, size);
        expect(find.textContaining(_en.recordsPartOf(50, 300)), findsOneWidget);
        expect(find.textContaining('300'), findsWidgets);
        final oldest = find.textContaining('ORD-2026-0001');
        for (var i = 0; i < 60 && oldest.evaluate().isEmpty; i++) {
          await tester.drag(_rows, const Offset(0, -6000));
          await _settle(tester);
        }
        expect(oldest, findsWidgets);
        expect(server.pagesAsked.map((a) => a.limit).toSet(), {50}, reason: 'never the whole list at once');
        expect(find.textContaining(_en.recordsPartOf(50, 300)), findsNothing);
      });

      testWidgets('a text finds an order far down, and a person keeps the place when one more comes', (tester) async {
        final server = await _openPage(tester, size);
        await tester.enterText(find.byType(TextField).first, 'ORD-2026-0007');
        await tester.pump(const Duration(milliseconds: 350));
        await _settle(tester);
        expect(find.byWidgetPredicate((w) => w.key == const ValueKey('records-row-order-7') || w.key == const ValueKey('records-card-order-7')), findsWidgets);
        await tester.enterText(find.byType(TextField).first, '');
        await tester.pump(const Duration(milliseconds: 350));
        await _settle(tester);
        await tester.drag(_rows, const Offset(0, -3000));
        await _settle(tester);
        final place = tester.state<ScrollableState>(_rows).position.pixels;
        expect(place, greaterThan(500));
        server.seedConfirmed(_ws, subjectId: 'c-bo', lines: const [_Server._hours], orderedOn: _now);
        ProviderScope.containerOf(tester.element(find.byType(CustomerOrdersScreen))).invalidate(customerOrderPagesProvider);
        await _settle(tester);
        expect(tester.state<ScrollableState>(_rows).position.pixels, place);
        expect(find.textContaining('301'), findsWidgets);
      });

      testWidgets('a text that finds nothing leaves the filter, says so, and is taken back', (tester) async {
        await _openPage(tester, size);
        await tester.enterText(find.byType(TextField).first, 'nobody');
        await tester.pump(const Duration(milliseconds: 350));
        await _settle(tester);
        expect(find.byKey(const ValueKey('records-none-found')), findsOneWidget);
        expect(find.text('nobody'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('records-show-all')));
        await tester.pump(const Duration(milliseconds: 350));
        await _settle(tester);
        expect(find.byKey(const ValueKey('records-none-found')), findsNothing);
        expect(find.textContaining(_en.recordsPartOf(50, 300)), findsOneWidget);
        expect(find.text(_en.recordsTotalOfFound), findsOneWidget, reason: 'the amount is that of all 300');
      });
    });
  }
}

/// The scroll that holds the rows.
final _rows = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// Opens the page of the orders over 300 of them.
Future<_Server> _openPage(WidgetTester tester, Size size) async {
  final server = _Server(300);
  final customers = FakeBillingCustomerRepository()
    ..seed(_ws, _customer('c-lumi', 'Atelier Lumi'))
    ..seed(_ws, _customer('c-bo', 'bo & fils'));
  await pumpApp(
    tester,
    null,
    router: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => const CustomerOrdersScreen())]),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingCustomersReadableProvider.overrideWithValue(true),
      customerOrderRepositoryProvider.overrideWithValue(server),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.billingCustomers, WorkspaceFeature.salesOrders, //
      }),
    ],
  );
  await _settle(tester);
  return server;
}
