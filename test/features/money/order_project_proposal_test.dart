// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What decides an order stands first: its type and its project beside the customer. The one project running for a customer is
// proposed, and "Not for a project" refuses it for good; a draft opened again keeps what was saved, and a project book that
// cannot be read proposes nothing and says so.
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/four_line_quote.dart' show settleLines;
import 'support/order_editor.dart';

/// The project book of these tests: one project running for Atelier Lumi beside one over and one to come, two running for
/// Boulangerie Noor.
TestProjectBook _book() => TestProjectBook([
  projectOf('c-1', id: 'p-1', title: 'Shop fitting'),
  projectOf('c-1', id: 'p-old', title: 'Old shop', ends: '2020-06-01'),
  projectOf('c-1', id: 'p-later', title: 'Second shop', starts: '2099-01-01'),
  projectOf('c-2', id: 'p-2', title: 'New oven'),
  projectOf('c-2', id: 'p-3', title: 'New window'),
]);

/// The choice shown in the picker [key]; null when the page has none.
Object? _shown(WidgetTester tester, String key) {
  final field = find.descendant(of: find.byKey(ValueKey(key)), matching: find.byWidgetPredicate((w) => w is DropdownButton<Object?> || w is DropdownButton<String> || w is DropdownButton<OrderType>));
  if (field.evaluate().isEmpty) return null;
  return switch (tester.widget(field)) {
    DropdownButton<String>(:final value) => value,
    DropdownButton<OrderType>(:final value) => value,
    _ => null,
  };
}

/// Saves the draft and answers the header the server holds.
Future<CustomerOrderHeader> _saved(WidgetTester tester, OpenOrder open) async {
  await tester.tap(find.byKey(const ValueKey('order-save-draft')));
  await settleLines(tester);
  return (await open.orders.orderById(open.workspaceId, 'order-1')).draftHeader;
}

/// A draft for Atelier Lumi, with the kind [header] names.
OrderDraftInput _draft([CustomerOrderHeader header = const CustomerOrderHeader()]) => OrderDraftInput(
  subjectId: 'c-1',
  lines: const [StandaloneLine(description: 'Consulting', quantity: '2', unitCode: 'day', unitLabel: 'day', unitPrice: '450.00')],
  header: header,
);

void main() {
  const notFor = 'Not for a project';

  testWidgets('the type stands beside the customer and the project before the lines; payment and contact come after them', (tester) async {
    await openOrderEditor(tester, book: _book());
    await chooseOrderCustomer(tester, 'c-1');
    final customer = tester.getRect(find.byKey(const ValueKey('order-customer')));
    final type = tester.getRect(find.byKey(const ValueKey('order-type')));
    final lines = tester.getRect(find.byKey(const ValueKey('order-lines-head'))).top;
    expect(type.left, greaterThan(customer.right));
    expect(type.top, lessThan(customer.bottom));
    expect(tester.getRect(find.byKey(const ValueKey('order-project'))).bottom, lessThan(lines));
    final more = tester.getRect(find.text('More about this order')).top;
    expect(more, greaterThan(tester.getRect(find.byKey(const ValueKey('order-add-line'))).bottom));
    expect(tester.getRect(find.byKey(const ValueKey('order-payment-method'))).top, greaterThan(more));
  });

  testWidgets('the one project running for the customer is proposed, said to be a proposal, and saved with the order', (tester) async {
    final open = await openOrderEditor(tester, book: _book());
    expect(_shown(tester, 'order-type'), OrderType.sales);
    await chooseOrderCustomer(tester, 'c-1');
    expect(_shown(tester, 'order-type'), OrderType.project);
    expect(_shown(tester, 'order-project'), 'p-1');
    expect(find.textContaining('The only project running for this customer'), findsOneWidget);
    final header = await _saved(tester, open);
    expect((header.type, header.projectId), (OrderType.project, 'p-1'));
  });

  testWidgets('"Not for a project" refuses the proposal, and it stays refused for the next customers and after a save', (tester) async {
    final open = await openOrderEditor(tester, book: _book());
    await chooseOrderCustomer(tester, 'c-1');
    await chooseInPicker(tester, 'order-project', 'order-project-none');
    expect(_shown(tester, 'order-type'), OrderType.sales);
    expect(find.text(notFor), findsOneWidget);
    await chooseOrderCustomer(tester, 'c-2');
    await chooseOrderCustomer(tester, 'c-1');
    expect(_shown(tester, 'order-type'), OrderType.sales);
    final header = await _saved(tester, open);
    expect((header.type, header.projectId), (OrderType.sales, null));
    expect(_shown(tester, 'order-type'), OrderType.sales);
  });

  testWidgets('another customer takes the proposal away, and gets its own only when one project runs for it', (tester) async {
    await openOrderEditor(tester, book: _book());
    await chooseOrderCustomer(tester, 'c-1');
    await chooseOrderCustomer(tester, 'c-2');
    expect(_shown(tester, 'order-type'), OrderType.sales, reason: 'two projects run for it: the person chooses');
    expect(_shown(tester, 'order-project'), '');
    await chooseOrderCustomer(tester, 'c-1');
    expect(_shown(tester, 'order-project'), 'p-1');
  });

  testWidgets('what the person chose stays when the customer changes', (tester) async {
    await openOrderEditor(tester, book: _book());
    await chooseInPicker(tester, 'order-type', 'order-type-retail');
    await chooseOrderCustomer(tester, 'c-1');
    expect(_shown(tester, 'order-type'), OrderType.retail);
    expect(find.byKey(const ValueKey('order-project')), findsNothing);
  });

  testWidgets('a draft saved without a project opens without one, also when one runs for its customer', (tester) async {
    await openOrderEditor(tester, book: _book(), saved: _draft());
    expect(_shown(tester, 'order-type'), OrderType.sales);
    expect(_shown(tester, 'order-project'), '');
    await chooseOrderCustomer(tester, 'c-2');
    await chooseOrderCustomer(tester, 'c-1');
    expect(_shown(tester, 'order-type'), OrderType.sales);
  });

  testWidgets('a draft saved with a project opens with it, and is not said to be proposed', (tester) async {
    await openOrderEditor(tester, book: _book(), saved: _draft(const CustomerOrderHeader().withKind(OrderType.project, projectId: 'p-old')));
    expect(_shown(tester, 'order-type'), OrderType.project);
    expect(_shown(tester, 'order-project'), 'p-old');
    expect(find.textContaining('The only project running for this customer'), findsNothing);
  });

  testWidgets('a project book that cannot be read proposes nothing and says so; read again, it proposes', (tester) async {
    final book = _book()..fails = true;
    await openOrderEditor(tester, book: book);
    await chooseOrderCustomer(tester, 'c-1');
    expect(_shown(tester, 'order-type'), OrderType.sales);
    expect(find.textContaining('The projects could not be read'), findsOneWidget);
    book.fails = false;
    await tester.tap(find.byKey(const ValueKey('order-projects-retry')));
    await settleLines(tester);
    expect(_shown(tester, 'order-project'), 'p-1');
    expect(find.textContaining('The projects could not be read'), findsNothing);
  });
}
