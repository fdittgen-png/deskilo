// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A membership with a price is sold by the month: the desk chooses today or the first of the next month and reads which days
// the first price covers and from when the price is asked again; any other product asks nothing of the kind. A client's own
// purchase says the same sentence and starts today. The days are those of the business, not of the machine.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/sessions/domain/class_purchase.dart';
import 'package:deskilo/features/sessions/domain/membership_month.dart';
import 'package:deskilo/features/sessions/domain/session_desk_customers.dart';
import 'package:deskilo/features/sessions/presentation/class_buy_dialog.dart';
import 'package:deskilo/features/sessions/presentation/session_sell_pass_sheet.dart';
import 'package:deskilo/features/sessions/providers/class_directory_provider.dart';
import 'package:deskilo/features/sessions/providers/session_desk_customer_providers.dart';
import 'package:deskilo/features/sessions/providers/session_product_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/in_memory_desk_tasks.dart';
import '../../helpers/pump_app.dart';

const _clara = DeskCustomer(memberId: 'm-clara', name: 'Clara Petit');
const _monthly = SessionProduct(
  id: 'p-month',
  kind: SessionProductKind.membership,
  name: 'Every class',
  priceMinor: 6900,
  currency: 'EUR',
);
const _free = SessionProduct(id: 'p-free', kind: SessionProductKind.membership, name: 'Team', priceMinor: 0, currency: 'EUR');
const _pass = SessionProduct(
  id: 'p-ten',
  kind: SessionProductKind.sessionPass,
  name: 'Ten classes',
  priceMinor: 12000,
  currency: 'EUR',
  sessions: 10,
  validityDays: 180,
);

/// The machine is still on 19 January when the day of the business is the 20th.
final _machine = DateTime(2027, 1, 19, 23, 30);
final _today = DateTime(2027, 1, 20);

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key).last);
  await tester.pumpAndSettle();
  await tester.tap(_key(key).last);
  await tester.pumpAndSettle();
}

/// Opens the sale of [product] to Clara, sent to [tasks], on the business's day [today].
Future<void> _sale(WidgetTester tester, InMemoryDeskTasks tasks, SessionProduct product, {DateTime? today}) async {
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        key: const ValueKey('open'),
        onPressed: () => showSellPassSheet(context, workspaceId: 'ws-1', customer: _clara),
        child: const Text('Sell'),
      ),
    ),
    overrides: [
      myPermissionsProvider.overrideWithValue({WorkspacePermission.issueInvoices, WorkspacePermission.manageBilling}),
      clockProvider.overrideWithValue(FixedClock(_machine)),
      realClockProvider.overrideWithValue(FixedClock(_machine)),
      businessDateOfProvider.overrideWithValue((_) => today ?? _today),
      deskTasksPortProvider.overrideWithValue(tasks),
      sessionProductsProvider.overrideWith((ref, ws) async => [product]),
    ],
  );
  await tester.pumpAndSettle();
  await _tap(tester, 'open');
}

/// Offers [products] for one class and sells none of them.
class _Shop implements ClassDirectory {
  _Shop(this.products);

  final List<ClassPassOption> products;

  /// What each purchase said of the months, and every answer lost.
  final months = <bool>[];

  @override
  Future<ClassBuyOffer> offer(String workspaceId, String sessionId) async =>
      ClassBuyOffer(seller: 'Studio', cancelHours: 12, holdMinutes: 15, products: products);

  @override
  Future<ClassBuyOutcome> buy(String workspace, String session, String? product,
      {required String requestId, PersonalInfo? buyer, bool monthly = false}) async {
    months.add(monthly);
    throw Exception('offline');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('the first price covers what is left of the month, over the end of a year and of a February too', () {
    expect(firstMonthFrom(DateTime(2027, 12, 31)), (from: DateTime(2027, 12, 31), to: DateTime(2027, 12, 31), next: DateTime(2028)));
    expect(firstMonthFrom(DateTime(2028, 2)), (from: DateTime(2028, 2), to: DateTime(2028, 2, 29), next: DateTime(2028, 3)));
  });

  testWidgets('from today unless told otherwise: the sentence says the days, and no start is sent', (tester) async {
    final tasks = InMemoryDeskTasks();
    await _sale(tester, tasks, _monthly);
    expect(
      find.text('The first price covers Jan 20, 2027 to Jan 31, 2027, and from Feb 1, 2027 the price is asked again every month.'),
      findsOneWidget,
    );
    await _tap(tester, 'desk-task-sell-submit');
    expect(tasks.sent.single.args, {'holder': 'm-clara', 'product': 'p-month'});
  });

  testWidgets('from the first of the next month: the sentence follows, and that day is sent', (tester) async {
    final tasks = InMemoryDeskTasks();
    await _sale(tester, tasks, _monthly, today: DateTime(2026, 12, 31));
    expect(find.text('From Jan 1, 2027'), findsOneWidget);
    await _tap(tester, 'sell-pass-start-next');
    expect(
      find.text('The first price covers Jan 1, 2027 to Jan 31, 2027, and from Feb 1, 2027 the price is asked again every month.'),
      findsOneWidget,
    );
    expect(find.text('Valid from Jan 1, 2027, paid later'), findsOneWidget, reason: 'nothing is valid at once then');
    await _tap(tester, 'desk-task-sell-submit');
    expect(tasks.sent.single.args['start'], DateTime(2027));
  });

  for (final product in const [_pass, _free]) {
    testWidgets('${product.name}: no start is asked and no month is spoken of', (tester) async {
      final tasks = InMemoryDeskTasks();
      await _sale(tester, tasks, product);
      expect(_key('sell-pass-start'), findsNothing);
      expect(find.textContaining('The first price covers'), findsNothing);
      await _tap(tester, 'desk-task-sell-submit');
      expect(tasks.sent.single.args.containsKey('start'), isFalse);
    });
  }

  testWidgets('a client who buys reads the price a month and the days it covers, for a membership alone', (tester) async {
    final shop = _Shop(const [
            ClassPassOption(id: 'm', name: 'Every class', priceMinor: 6900, currency: 'EUR', monthly: true),
            ClassPassOption(id: 'p', name: 'Ten classes', priceMinor: 12000, currency: 'EUR'),
    ]);
    await pumpApp(
      tester,
      Scaffold(
        body: ClassBuyDialog(
          directory: shop,
          row: ClassListing(id: 'c1', workspace: 'ws-1', service: 'Pilates', name: 'Studio', start: _today, end: _today, capacity: 6, left: 2),
          format: const AppFormat(locale: 'en', currencyCode: 'EUR'),
          now: () => _machine,
          today: () => _today,
          onPay: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Every class · €69.00 a month'), findsOneWidget);
    expect(find.text('Ten classes · €120.00'), findsOneWidget);
    expect(
      find.text('The first price covers Jan 20, 2027 to Jan 31, 2027, and from Feb 1, 2027 the price is asked again every month.'),
      findsOneWidget,
    );
    await _tap(tester, 'class-buy-confirm');
    expect(shop.months, [true], reason: 'the sale by the month was read');
  });

  testWidgets('a pass says nothing of a month, on the page and to the server', (tester) async {
    final shop = _Shop(const [ClassPassOption(id: 'p', name: 'Ten classes', priceMinor: 12000, currency: 'EUR')]);
    await pumpApp(
      tester,
      Scaffold(
        body: ClassBuyDialog(
          directory: shop,
          row: ClassListing(id: 'c1', workspace: 'ws-1', service: 'Pilates', name: 'Studio', start: _today, end: _today, capacity: 6, left: 2),
          format: const AppFormat(locale: 'en', currencyCode: 'EUR'),
          now: () => _machine,
          today: () => _today,
          onPay: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('The first price covers'), findsNothing);
    await _tap(tester, 'class-buy-confirm');
    expect(shop.months, [false]);
  });

  test('the offer of the server says by its kind which pass is asked every month', () {
    ClassPassOption read(String kind, int price) => classBuyOfferFromJson({
      'seller': 'Studio', 'cancel_hours': 12, 'hold_minutes': 15, 'covered': false,
      'products': [{'id': 'p', 'name': 'P', 'kind': kind, 'price_minor': price, 'currency': 'EUR'}],
    }).products.single;
    expect(read('membership', 6900).monthly, isTrue);
    expect(read('membership', 0).monthly, isFalse);
    expect(read('session_pass', 6900).monthly, isFalse);
  });
}
