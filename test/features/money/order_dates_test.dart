// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day an order and its lines are wanted by and the day they ship, as the issuer sees them: the order's JSON gives
// each line's days with where they come from; in the editor a line's day field is locked, with the reason, while the
// order's own day is set; the seller's ship days move without a revision at the order's own version; an order with
// goods past their day is late; and the confirmation prints both days.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_order_dates.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/date_field.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_missing_text.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, JsonReader;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/open_line.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

StandaloneLine _line(String description, {DateTime? wanted, String supply = 'general'}) => StandaloneLine(
  description: description,
  quantity: '2',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '10',
  supply: supply,
  requestedOn: wanted,
);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens [screen] over a fake whose orders [seed] makes once the space is known; answers the fake and the space.
Future<({FakeCustomerOrderRepository orders, String workspaceId, DateTime today})> _open(
  WidgetTester tester,
  Widget screen,
  Future<void> Function(FakeCustomerOrderRepository orders, String workspaceId, DateTime today) seed,
) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  var clockNow = DateTime(2026, 11, 21);
  final orders = FakeCustomerOrderRepository(clock: () => clockNow);
  final customers = FakeBillingCustomerRepository();
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => screen)],
    ),
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      // these pages are reached with the customers' feature on
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.issueInvoices,
        WorkspacePermission.viewFinances,
      }),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  final now = container.read(clockProvider).now();
  final today = DateTime(now.year, now.month, now.day);
  clockNow = today;
  customers.seed(workspaceId, _lumi);
  await seed(orders, workspaceId, today);
  container
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-1')));
  await _settle(tester);
  return (orders: orders, workspaceId: workspaceId, today: today);
}

/// The date field of line [index] in the editor.
AppDateField _lineField(WidgetTester tester, int index) => tester.widget<AppDateField>(
  find.descendant(of: find.byKey(ValueKey('order-line-$index-wanted-by')), matching: find.byType(AppDateField)),
);

void main() {
  test("each line's days are read by its identity, with where they come from; a server before them gives none", () {
    final read = lineDatesOf(
      JsonReader.of({
        'line_dates': {
          'l-1': {
            'requested_on': '2026-11-20',
            'requested_source': 'order',
            'ship_confirmed_on': '2026-11-24',
            'ship_source': 'line',
            'late_vs_requested': true,
          },
          'l-2': {'requested_on': null, 'requested_source': 'none', 'ship_confirmed_on': null, 'ship_source': 'none'},
        },
      }),
    );
    final one = read['l-1']!;
    expect(
      (one.requestedOn, one.requestedSource, one.shipOn, one.shipSource, one.lateVsRequested),
      (DateTime(2026, 11, 20), OrderDateSource.order, DateTime(2026, 11, 24), OrderDateSource.line, true),
    );
    expect((read['l-2']!.requestedOn, read['l-2']!.lateVsRequested), (null, false));
    expect(lineDatesOf(JsonReader.of(<String, Object?>{})), isEmpty);
    final ship = OrderShipDates.fromJson(JsonReader.of(<String, Object?>{}));
    expect((ship.shipOn, ship.version, ship.late), (null, 0, false));
  });

  test("a line's day before the order's date is refused, and said in words", () {
    final on = DateTime(2026, 11, 16);
    expect(
      () => demoLinesDated([_line('A'), _line('B', wanted: DateTime(2026, 11, 10))], null, on),
      throwsA(isA<OrderRefusal>().having((r) => r.missing, 'missing', ['line_2_requested_on'])),
    );
    // the order's day replaces every line's
    final dated = demoLinesDated([_line('A'), _line('B', wanted: DateTime(2026, 11, 10))], DateTime(2026, 11, 20), on);
    expect([for (final l in dated) l.requestedOn], [DateTime(2026, 11, 20), DateTime(2026, 11, 20)]);
    expect(
      salesDocumentMissingList(_en, ['line_2_requested_on', 'line_1_ship_confirmed_on', 'ship_confirmed_on']),
      [
        _en.standaloneInvoiceMissingLine('2', _en.orderFieldRequestedOn),
        _en.standaloneInvoiceMissingLine('1', _en.orderFieldShipsOn),
        _en.orderFieldShipsOn,
      ].join('; '),
    );
  });

  test('ship days move at the order\'s version without a revision; a stale version is refused; late goods are '
      'listed as late', () async {
    final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 11, 21))
      ..seedConfirmed(
        'w',
        subjectId: 'c-1',
        lines: [
          _line('Mugs', supply: 'goods'),
          _line('Aprons'),
        ],
        orderedOn: DateTime(2026, 11, 16),
      );
    final before = await orders.orderById('w', 'order-1');
    final lines = before.current!.lines;
    final version = await orders.setShipDates(
      'w',
      'order-1',
      expectedVersion: 0,
      input: OrderShipDatesInput(lines: {lines.first.lineId!: DateTime(2026, 11, 20)}),
    );
    expect(version, 1);
    final after = await orders.orderById('w', 'order-1');
    expect(after.revisions, hasLength(1), reason: 'a ship day makes no revision');
    expect(after.current!.lineDates[lines.first.lineId]?.shipOn, DateTime(2026, 11, 20));
    expect(after.ship.late, isTrue, reason: 'its goods ship on a day already past');
    expect([for (final o in (await orders.orders('w', late: true)).orders) o.id], ['order-1']);
    await expectLater(
      orders.setShipDates('w', 'order-1', expectedVersion: 0, input: const OrderShipDatesInput()),
      throwsA(isA<OrderRefusal>().having((r) => r.kind, 'kind', OrderRefusalKind.stale)),
    );
    // the order's day: every line takes it, and the order is no longer late
    await orders.setShipDates(
      'w',
      'order-1',
      expectedVersion: 1,
      input: OrderShipDatesInput(orderDay: DateTime(2026, 11, 25)),
    );
    final whole = await orders.orderById('w', 'order-1');
    expect(whole.ship.shipOn, DateTime(2026, 11, 25));
    expect({for (final l in lines) whole.current!.lineDates[l.lineId]?.shipSource}, {OrderDateSource.order});
    expect(whole.ship.late, isFalse);
  });

  test('only goods left to deliver make an order late: not a line that left whole, nor goods that left with the '
      'invoice', () async {
    for (final withInvoice in [false, true]) {
      var delivered = const <String, ExactQuantity>{};
      final orders =
          FakeCustomerOrderRepository(clock: () => DateTime(2026, 11, 21))
            ..deliveredOf = ((_, _) => delivered)
            ..goodsLeaveWithInvoice = (() => withInvoice)
            ..seedConfirmed(
              'w',
              subjectId: 'c-1',
              lines: [
                _line('Mugs', supply: 'goods', wanted: DateTime(2026, 11, 20)),
                _line('Plates', supply: 'goods', wanted: DateTime(2026, 11, 25)),
              ],
              orderedOn: DateTime(2026, 11, 16),
            );
      final open = await orders.orderById('w', 'order-1');
      expect(open.ship.late, isTrue, reason: 'the mugs were wanted yesterday');
      if (withInvoice) {
        orders.seedInvoicedLast('w', 'INV-1');
      } else {
        final mugs = orders.deliveryOf('w', 'order-1')!.lines.first;
        delivered = {mugs.lineId: mugs.ordered};
      }
      expect((await orders.orderById('w', 'order-1')).ship.late, isFalse, reason: 'with the invoice: $withInvoice');
      expect((await orders.orders('w', late: true)).orders, isEmpty);
    }
  });

  testWidgets("while the order's own day is set, each line's day field is locked and says why", (tester) async {
    await _open(tester, const CustomerOrderEditorScreen(orderId: 'order-1'), (orders, workspaceId, today) async {
      await orders.saveDraft(
        workspaceId,
        input: OrderDraftInput(
          subjectId: 'c-1',
          lines: [_line('Aprons'), _line('Mugs')],
          orderedOn: today,
          requestedOn: today.add(const Duration(days: 5)),
        ),
      );
    });
    for (final i in [0, 1]) {
      await openLine(tester, i);
      expect(_lineField(tester, i).enabled, isFalse);
      expect(_lineField(tester, i).helper, _en.orderLineDateSetByOrder);
    }
  });

  testWidgets('without an order day, each line keeps a day of its own, open to change', (tester) async {
    final setup = await _open(tester, const CustomerOrderEditorScreen(orderId: 'order-1'), (
      orders,
      workspaceId,
      today,
    ) async {
      await orders.saveDraft(
        workspaceId,
        input: OrderDraftInput(
          subjectId: 'c-1',
          lines: [
            _line('Aprons', wanted: today.add(const Duration(days: 3))),
            _line('Mugs'),
          ],
          orderedOn: today,
        ),
      );
    });
    expect(_lineField(tester, 0).enabled, isTrue);
    expect(_lineField(tester, 0).helper, isNull);
    expect(_lineField(tester, 0).value, setup.today.add(const Duration(days: 3)));
    expect(_lineField(tester, 1).value, isNull);
  });

  testWidgets("the order's page says when it ships, and its confirmation prints the day wanted and the ship day", (
    tester,
  ) async {
    await _open(tester, const CustomerOrderScreen(orderId: 'order-1'), (orders, workspaceId, today) async {
      orders
        ..seedConfirmed(
          workspaceId,
          subjectId: 'c-1',
          lines: [_line('Linen apron')],
          orderedOn: today,
          extras: (requestedOn: today.add(const Duration(days: 4)), buyerReference: '', notes: ''),
        )
        ..seedShipDayLast(workspaceId, today.add(const Duration(days: 3)));
    });
    expect(find.byKey(const ValueKey('order-ship-days')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-line-0-ships-on')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-line-0-wanted-by')), findsOneWidget);
    // the ship days sheet (OrderShipDatesSheet.show) opens on the order's day, each line locked under it with the reason
    await tester.ensureVisible(find.byKey(const ValueKey('order-ship-days-open')));
    await tester.tap(find.byKey(const ValueKey('order-ship-days-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('order-ship-day-order')), findsOneWidget);
    expect(tester.widget<AppDateField>(find.byKey(const ValueKey('order-ship-day-line-0'))).enabled, isFalse);
    await tester.tap(find.byKey(const ValueKey('order-ship-days-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('order-ship-day-order')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('order-print')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('order-print-quick')));
    await tester.pumpAndSettle();
    final text = tester
        .widgetList<Text>(
          find.descendant(of: find.byKey(const ValueKey('report-quick-preview')), matching: find.byType(Text)),
        )
        .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
        .join('\n');
    expect(text, contains(_en.orderFieldRequestedOn));
    expect(text, contains(_en.orderFieldShipsOn));
  });
}
