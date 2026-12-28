// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo says why money on an order gets no deposit invoice, and lists the payments without a document, by the rule of
// order_payments_left_out_v1 on the server.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/order_payments_left_out_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const home = demoFirstSpaceId;
  late ProviderContainer container;
  late FakeCustomerOrderRepository orders;
  late DemoMoney money;
  late DemoFixture fixture;
  late String customer;
  var request = 0;

  setUp(() async {
    fixture = DemoFixture.build();
    container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    await container.read(currentWorkspaceProvider.future);
    orders = container.read(customerOrderRepositoryProvider) as FakeCustomerOrderRepository;
    money = fixture.space(DemoSpaceKey.home).money;
    // the owner who records a payment may confirm it too
    money.eventRepository!.policies
      ..removeWhere((p) => p.eventType == 'payment')
      ..add(ValidationPolicy.defaults(home, 'payment').copyWith(ownerMaySelfValidate: true));
    customer = (await orders.orders(home)).orders.first.subjectId;
  });
  tearDown(() => container.dispose());

  /// Moves the business to [country], or leaves it without VAT.
  void business({String? country, String regime = 'vat_registered'}) {
    final all = fixture.workspaces.workspaces;
    final at = all.indexWhere((w) => w.id == home);
    all[at] = all[at].copyWith(countryCode: country ?? all[at].countryCode, vatRegime: regime);
  }

  /// A confirmed order over 100.00.
  Future<String> order() async {
    const line = StandaloneLine(
      description: 'Work',
      quantity: '1',
      unitCode: 'unit',
      unitLabel: 'unit',
      unEceCode: 'C62',
      unitPrice: '83.33',
    );
    final saved = await orders.saveDraft(
      home,
      input: OrderDraftInput(subjectId: customer, lines: const [line], header: const CustomerOrderHeader()),
    );
    await orders.confirm(home, saved.orderId, revision: saved.revision, version: saved.version);
    return saved.orderId;
  }

  DateTime today() => money.standaloneInvoiceCommands.today;

  /// Records [cents] on the order [id], [daysAgo]; the event it answers.
  Future<String> record(String id, int cents, {int daysAgo = 0}) => orders.recordPayment(
    home,
    id,
    input: OrderPaymentInput(
      amountMinor: cents,
      method: PaymentMethod.bankTransfer,
      paidOn: DateTime(today().year, today().month, today().day - daysAgo),
      note: 'advance',
    ),
    requestId: 'left-out-${++request}',
  );
  Future<void> pay(String id, int cents, {int daysAgo = 0}) async =>
      money.eventRepository!.respond(await record(id, cents, daysAgo: daysAgo), accept: true);

  /// The payments of the order [id] that the list of the last days names.
  Future<List<OrderPaymentLeftOut>> listed(String id, {int from = 5, int to = 0}) async {
    final now = today();
    final rows = await container.read(orderPaymentsLeftOutReaderProvider).read((
      workspaceId: home,
      from: DateTime(now.year, now.month, now.day - from),
      to: DateTime(now.year, now.month, now.day - to),
    ));
    return [for (final r in rows) if (r.orderId == id) r];
  }

  test('in a country without a deposit invoice the form is told so, and the confirmed payment is listed', () async {
    business(country: 'DE');
    final id = await order();
    final said = (await orders.orderById(home, id)).payment.deposits!;
    expect((said.noneReason, said.applies), (NoDepositReason.country, false));
    await pay(id, 4000);
    await record(id, 1000);
    final row = (await listed(id)).single;
    expect((row.amountMinor, row.reason, row.canBeMade, row.earlier), (4000, NoDepositReason.country, false, false));
    expect((row.currency, row.orderReference.isEmpty, row.customer.isEmpty), (orders.currency, false, false));
    business(country: 'DE', regime: 'vat_exempt');
    expect((await orders.orderById(home, id)).payment.deposits!.noneReason, isNull);
    expect(await listed(id), isEmpty, reason: 'a business without VAT owes none');
  });

  test('a payment of before the period is marked, and one after it is not there', () async {
    business(country: 'DE');
    final id = await order();
    await pay(id, 4000, daysAgo: 10);
    await pay(id, 1000);
    expect([for (final r in await listed(id)) (r.amountMinor, r.earlier)], [(4000, true), (1000, false)]);
    expect([for (final r in await listed(id, from: 12, to: 3)) (r.amountMinor, r.earlier)], [(4000, false)]);
  });

  test('where the country knows it, the deposit invoice is made from the list and the payment leaves it', () async {
    business(country: 'DE');
    final id = await order();
    await pay(id, 4000);
    business(country: 'FR');
    final row = (await listed(id)).single;
    expect((row.reason, row.canBeMade), (NoDepositReason.notMade, true));
    money.invoiceMissing = ['seller_address'];
    expect((await orders.makeDeposit(home, id, paymentId: row.paymentId)).state, PaymentDepositState.missing);
    final gap = (await listed(id)).single;
    expect(gap.reason, NoDepositReason.missing);
    expect(gap.missing, ['seller_address']);
    money.invoiceMissing = [];
    expect((await orders.makeDeposit(home, id, paymentId: row.paymentId)).state, PaymentDepositState.made);
    expect(await listed(id), isEmpty);
    await pay(await order(), 4000);
    expect(await listed(id), isEmpty, reason: 'a payment that made its invoice at once never stands there');
  });

  test('a cancelled order is no sale any more', () async {
    business(country: 'DE');
    final id = await order();
    await pay(id, 4000);
    await orders.cancel(home, id, reason: 'no longer needed');
    expect(await listed(id), isEmpty);
  });
}
