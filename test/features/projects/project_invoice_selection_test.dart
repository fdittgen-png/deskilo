// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The task openProjectInvoice opens, which chooses the work of a project for an invoice, on a phone and at the desk: what is ticked at the start,
// the reasons of what is not offered, an order that is invoiced already, the bills of the suppliers, the sums, and what
// a person sees when somebody was faster, when two VAT rates apply, when no answer came and on an older server.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/form_choice_controls.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart' show ProjectRow;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// A phone and a desk.
const _sizes = [Size(390, 844), Size(1440, 900)];

/// A sale of 100.00 on [day], in the [state] the server names, by [supplier] at a cost of 60.00 before VAT.
ProjectRow _sale(String id, {String day = '2026-12-12', String state = 'ready', String? supplier, String? invoice}) => {
  ...entry(id, 'Sale', label: 'Work $id', sell: 100, supplier: supplier, invoice: invoice),
  'day': day,
  'state': state,
  if (supplier != null) ...{'cost': null, 'cost_net': 60},
};

/// The server's refusal of an invoice with the keys [details].
Refusal _refusal(Map<String, Object?> details) =>
    Refusal(code: DkCode.dkg11, message: 'refused', details: jsonEncode(details));

/// The orders of the business: one of the project, invoiced, and one that is not; or, with [fails], none could be read.
class _Orders extends Fake implements CustomerOrderRepository {
  _Orders({this.fails = false});

  bool fails;
  int reads = 0;

  @override
  Future<SalesListPage<CustomerOrderRow>> ordersPage(
    String workspaceId,
    SalesListQuery query, {
    Map<String, Object?>? after,
    int limit = salesListPageSize,
    SalesListKnown known = nothingKnown,
    bool fresh = true,
  }) async {
    reads++;
    if (fails) throw Exception('SocketException: Connection reset by peer');
    Map<String, Object?> order(String id, {Map<String, Object?>? invoicing}) => {
      'order_id': id, 'subject_id': 'c-1', 'reference': 'A-$id', 'status': 'confirmed', 'revisions': <Object>[],
      'order_type': 'project', 'project_id': 'p-1', 'invoicing': invoicing, //
    };
    final all = CustomerOrderList.fromJson([order('7', invoicing: {'invoice_id': 'i-1', 'number': 'R-1'}), order('8')]);
    return orderPageOf(all.orders, query);
  }
}

/// Opens the project over [door] in a window of [size] and presses Invoice.
Future<void> _open(
  WidgetTester tester,
  FakeProjectDoor door, {
  Size size = const Size(1440, 900),
  _Orders? orders,
  bool buys = true,
}) async {
  await pumpProjects(
    tester,
    door,
    at: '${Routes.moneyProjects}/p-1',
    size: size,
    clock: FixedClock(DateTime.utc(2026, 12, 12, 10)),
    permissions: {WorkspacePermission.issueInvoices, if (buys) WorkspacePermission.managePurchases},
    features: {
      WorkspaceFeature.standaloneInvoicing,
      WorkspaceFeature.serviceCategories,
      if (orders != null) WorkspaceFeature.salesOrders,
    },
    more: [if (orders != null) customerOrderRepositoryProvider.overrideWithValue(orders)],
  );
  await tester.tap(find.byKey(const ValueKey('project-invoice')));
  await settle(tester);
}

/// Presses what is keyed [key], after bringing it into sight.
Future<void> _press(WidgetTester tester, String key) async {
  final it = find.byKey(ValueKey(key));
  await tester.ensureVisible(it);
  await tester.tap(it);
  await settle(tester);
}

/// Whether the box keyed [key] is ticked.
bool? _ticked(WidgetTester tester, String key) => tester.widget<AppCheckbox>(find.byKey(ValueKey(key))).value;

/// What stands at the foot of the task.
Finder _foot(String text) =>
    find.descendant(of: find.byKey(const ValueKey('project-choice-foot')), matching: find.textContaining(text));

void main() {
  for (final size in _sizes) {
    testWidgets('${size.width.toInt()}: ready work is ticked, a later day is not, the rest says why', (tester) async {
      final door = FakeProjectDoor(
        entries: [
          _sale('a', supplier: 's-1'),
          _sale('b', day: '2026-12-01'),
          _sale('c', day: '2026-12-20'),
          _sale('d', state: 'in_review', invoice: 'd-1'),
          _sale('e', state: 'not_billable'),
          _sale('f', state: 'invoiced', invoice: 'i-1'),
        ],
      );
      await _open(tester, door, size: size);
      expect([for (final id in 'abc'.split('')) _ticked(tester, 'project-choice-$id')], [true, true, false]);
      expect(_ticked(tester, 'project-choice-all'), isNull, reason: 'a part of what is ready');
      expect(find.text(en.projectsSalesPlanned), findsWidgets);
      expect(_foot('€200.00'), findsOneWidget);
      expect(_foot('Dec 12, 2026').evaluate().length + _foot('12 Dec 2026').evaluate().length, 1);
      expect(_foot(en.projectsChoiceServedLater), findsNothing);
      expect(_foot(en.projectsChoiceBill('Studio Nord', '€60.00')), findsOneWidget);
      Finder held(String id, String text) =>
          find.descendant(of: find.byKey(ValueKey('project-held-$id')), matching: find.text(text));
      expect(held('d', en.projectsSalesOnDraft), findsOneWidget);
      expect(held('e', en.projectsNotBillable), findsOneWidget);
      expect(find.text(en.projectsChoiceInvoiced(1)), findsOneWidget);

      await _press(tester, 'project-choice-c');
      expect(_foot('€300.00'), findsOneWidget);
      expect(_foot(en.projectsChoiceServedLater), findsOneWidget);
      await _press(tester, 'project-choice-a');
      expect(find.byKey(const ValueKey('project-choice-bills')), findsNothing, reason: 'nobody else did that work');
      expect(door.callsOf('invoice'), isEmpty, reason: 'nothing is written before Create draft');
      expect(tester.takeException(), isNull);
    });

    testWidgets('${size.width.toInt()}: somebody was faster: the lines stand as they are now, the other ticks stay', (
      tester,
    ) async {
      final door = FakeProjectDoor(entries: [_sale('a'), _sale('b')]);
      await _open(tester, door, size: size);
      door.failures['invoice'] = _refusal({
        'field': 'entries',
        'reason': 'not_ready',
        'entries': [
          {'id': 'a', 'state': 'in_review', 'draft': 'd-9'},
        ],
      });
      door.entries[0] = _sale('a', state: 'in_review', invoice: 'd-9');
      await _press(tester, 'project-choice-create');
      expect(find.text(en.projectsChoiceOnDraft(1)), findsOneWidget);
      expect(find.byKey(const ValueKey('project-held-a')), findsOneWidget);
      expect(_ticked(tester, 'project-choice-b'), isTrue);
      expect(_foot('€100.00'), findsOneWidget);
    });
  }

  testWidgets('one tick takes all or none, and with none the draft is refused in words', (tester) async {
    final door = FakeProjectDoor(entries: [_sale('a'), _sale('b')]);
    await _open(tester, door);
    await _press(tester, 'project-choice-all');
    expect(_ticked(tester, 'project-choice-a'), isFalse);
    await _press(tester, 'project-choice-create');
    expect(_foot(en.projectsChoiceNothing), findsOneWidget);
    expect(door.callsOf('invoice'), isEmpty);
    await _press(tester, 'project-choice-all');
    expect(_foot(en.projectsChoiceNothing), findsNothing);
    expect(_foot('€200.00'), findsOneWidget);
  });

  testWidgets('the bills are left out with their one tick; who does not buy sees none', (tester) async {
    final door = FakeProjectDoor(entries: [_sale('a', supplier: 's-1')])..refused.add('invoice');
    await _open(tester, door);
    await _press(tester, 'project-choice-bills');
    await _press(tester, 'project-choice-create');
    expect(door.callsOf('invoice').single.$2, {
      'project': 'p-1',
      'request_id': isNotEmpty,
      'entries': ['a'],
      'bills': false,
    });
    await tester.pumpWidget(const SizedBox());
    await _open(tester, FakeProjectDoor(entries: [_sale('a', supplier: 's-1')]), buys: false);
    expect(find.byKey(const ValueKey('project-choice-bills')), findsNothing);
  });

  testWidgets('an order that is invoiced already is named and opened', (tester) async {
    await _open(tester, FakeProjectDoor(entries: [_sale('a')]), orders: _Orders());
    expect(find.text(en.projectsChoiceOrder('A-7')), findsOneWidget);
    expect(find.text(en.projectsChoiceOrder('A-8')), findsNothing);
    await _press(tester, 'project-choice-order-7');
    expect(find.text('customer-order-7'), findsOneWidget);
  });

  testWidgets('orders that could not be read are said and asked for again, and stop nothing', (tester) async {
    final orders = _Orders(fails: true);
    final door = FakeProjectDoor(entries: [_sale('a')])..refused.add('invoice');
    await _open(tester, door, orders: orders);
    expect(find.text(en.projectsChoiceOrdersUnread), findsOneWidget);
    orders.fails = false;
    await _press(tester, 'project-choice-orders-retry');
    expect(orders.reads, 2);
    expect(find.text(en.projectsChoiceOrder('A-7')), findsOneWidget);
    await _press(tester, 'project-choice-create');
    expect(door.callsOf('invoice'), hasLength(1));
  });

  testWidgets('two VAT rates: the day of the other rate is named', (tester) async {
    final door = FakeProjectDoor(entries: [_sale('a')]);
    door.failures['invoice'] = _refusal({
      'field': 'entries',
      'reason': 'mixed_rates',
      'days': ['2026-12-01', '2026-12-12'],
    });
    await _open(tester, door);
    await _press(tester, 'project-choice-create');
    final said = tester.widgetList<Text>(find.textContaining('Another VAT rate counts from')).single.data!;
    expect(said, contains('12'));
    expect(said, contains('Make two invoices'));
    expect(_ticked(tester, 'project-choice-a'), isTrue);
  });

  testWidgets('a project that was closed meanwhile offers nothing to create', (tester) async {
    final door = FakeProjectDoor(entries: [_sale('a')]);
    door.failures['invoice'] = _refusal({'field': 'project', 'reason': 'closed'});
    await _open(tester, door);
    await _press(tester, 'project-choice-create');
    expect(find.text(en.projectsClosedNow), findsOneWidget);
    expect(find.byKey(const ValueKey('project-choice-create')), findsNothing);
  });

  testWidgets('no answer: the same choice asks again under the same id, another choice under a new one', (tester) async {
    final door = FakeProjectDoor(entries: [_sale('a'), _sale('b')]);
    door.failures['invoice'] = Exception('SocketException: Connection reset by peer');
    await _open(tester, door);
    await _press(tester, 'project-choice-create');
    expect(find.text(en.projectsNoAnswer), findsOneWidget);
    await _press(tester, 'project-choice-create');
    await _press(tester, 'project-choice-b');
    await _press(tester, 'project-choice-create');
    final ids = [for (final c in door.callsOf('invoice')) c.$2['request_id']];
    // a press sends a request twice before it says that no answer came
    expect(ids.toSet(), hasLength(2));
    expect(ids.take(4).toSet(), hasLength(1), reason: 'two presses for one choice');
  });

  testWidgets('no answer, closed and opened again: the same choice still asks for the same draft', (tester) async {
    final door = FakeProjectDoor(entries: [_sale('a'), _sale('b')]);
    door.failures['invoice'] = Exception('SocketException: Connection reset by peer');
    await _open(tester, door);
    await _press(tester, 'project-choice-create');
    expect(find.text(en.projectsNoAnswer), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('form-sheet-cancel')));
    await settle(tester);
    expect(find.byKey(const ValueKey('project-choice-create')), findsNothing);
    await _press(tester, 'project-invoice');
    await _press(tester, 'project-choice-create');
    final ids = {for (final c in door.callsOf('invoice')) c.$2['request_id']};
    expect(door.callsOf('invoice').length, greaterThan(2), reason: 'asked before and after');
    expect(ids, hasLength(1));
  });

  testWidgets('a press on a line that stands on a draft opens that draft', (tester) async {
    final door = FakeProjectDoor(entries: [_sale('a'), _sale('b', state: 'in_review', invoice: 'd-1')])
      ..refused.add('draft');
    await _open(tester, door);
    await _press(tester, 'project-held-b');
    expect(find.byKey(const ValueKey('project-choice-create')), findsNothing, reason: 'the choice is left');
    expect(door.callsOf('draft').single.$2, {'id': 'b', 'project': 'p-1'});
    expect(door.callsOf('invoice'), isEmpty);
  });

  testWidgets('a cost from before that holds its VAT is said beside the bill', (tester) async {
    final old = {..._sale('a', supplier: 's-1'), 'cost': 72, 'cost_net': null};
    await _open(tester, FakeProjectDoor(entries: [old, _sale('b', supplier: 's-1')]));
    expect(_foot(en.projectsChoiceBillWithVat('Studio Nord', '€132.00', 1)), findsOneWidget);
    expect(_foot(en.projectsChoiceBill('Studio Nord', '€132.00')), findsNothing);
  });

  testWidgets('a hundred and first line is refused in words', (tester) async {
    final door = FakeProjectDoor(entries: [for (var i = 0; i < 101; i++) _sale('e${'$i'.padLeft(3, '0')}')]);
    await _open(tester, door);
    expect(_ticked(tester, 'project-choice-e099'), isTrue);
    await _press(tester, 'project-choice-e100');
    expect(_ticked(tester, 'project-choice-e100'), isFalse);
    expect(_foot(en.projectsChoiceFull(100)), findsOneWidget);
  });

  testWidgets('work that is not billable becomes billable, and is ticked', (tester) async {
    final door = FakeProjectDoor(entries: [_sale('a'), _sale('b', state: 'not_billable')]);
    await _open(tester, door);
    door.entries[1] = _sale('b');
    await _press(tester, 'project-held-billable-b');
    expect(door.callsOf('set_billable').single.$2, {'id': 'b', 'project': 'p-1', 'billable': true});
    expect(_ticked(tester, 'project-choice-b'), isTrue);
  });

  testWidgets('an older server that says no states keeps the button as it was', (tester) async {
    final door = FakeProjectDoor(entries: [entry('a', 'Sale')])..refused.add('invoice');
    await _open(tester, door);
    expect(door.callsOf('invoice').single.$2, {'project': 'p-1', 'request_id': isNotEmpty});
    expect(find.byKey(const ValueKey('project-choice-create')), findsNothing);
    expect(find.byType(StandaloneInvoiceScreen), findsNothing);
  });

  testWidgets('every time and sale says how far it is, and the card says that nobody is billed for it', (tester) async {
    final door = FakeProjectDoor(
      entries: [
        _sale('a'),
        _sale('b', state: 'in_review', invoice: 'd-1'),
        _sale('c', state: 'invoiced', invoice: 'i-1'),
        _sale('d', state: 'not_billable'),
        _sale('e', state: 'paused'),
      ],
    );
    await pumpProjects(tester, door, at: '${Routes.moneyProjects}/p-1', size: const Size(1280, 2400));
    await openPart(tester, en.projectsTabWork);
    Finder says(String id, String text) =>
        find.descendant(of: find.byKey(ValueKey('project-entry-state-$id')), matching: find.text(text));
    expect(says('a', en.invoiceTabToInvoice), findsOneWidget);
    expect(says('b', en.projectsSalesOnDraft), findsOneWidget);
    expect(says('c', en.invoicePageInvoiced), findsOneWidget);
    expect(says('d', en.projectsNotBillable), findsOneWidget);
    expect(says('e', en.mySessionsStateUnknown), findsOneWidget);
    for (final id in ['b', 'c', 'e']) {
      expect(find.byKey(ValueKey('project-entry-not-billable-$id')), findsNothing);
      expect(find.byKey(ValueKey('project-entry-billable-$id')), findsNothing);
    }
    await _press(tester, 'project-entry-not-billable-a');
    await _press(tester, 'project-entry-billable-d');
    expect([for (final c in door.callsOf('set_billable')) c.$2['billable']], [false, true]);
  });
}
