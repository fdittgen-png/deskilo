// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Delivered, not invoiced" on a customer's page: what stands there, who is offered a way out, what a failed way out says, and
// what is read again after one.
import 'dart:io' show SocketException;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/money/presentation/goods_back_seam.dart';
import 'package:deskilo/features/money/presentation/goods_with_customer_section.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/money/providers/goods_with_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/replacing_overrides.dart';

final _en = AppLocalizationsEn();
const _again = ValueKey('goods-invoice-again-inv-1');
const _back = ValueKey('goods-received-back-line-1');

/// Two pieces of one cancelled invoice.
final _held = [
  GoodsWithCustomer(
    invoiceId: 'inv-1',
    number: 'INV-7',
    lineId: 'line-1',
    name: 'Desk lamp',
    quantity: '2',
    unit: 'pc',
    onDelivery: true,
    since: DateTime.utc(2026, 12, 1, 12),
    movements: const ['m-1'],
  ),
];

/// A server whose answers the test sets, and that counts how often the list was read.
class _Port implements GoodsWithCustomerPort {
  /// What the list answers: goods, or null as a server of before.
  List<GoodsWithCustomer>? list = _held;

  /// What reading the list throws, if anything.
  Exception? unread;

  /// What "Invoice again" throws; null lets it make the draft.
  Exception? refusal;
  int reads = 0;
  final drafted = <String>[];

  @override
  Future<List<GoodsWithCustomer>?> ofInvoice(String workspaceId, String invoiceId) async => null;

  @override
  Future<List<GoodsWithCustomer>?> ofCustomer(String workspaceId, String memberId) async {
    reads++;
    if (unread case final error?) throw error;
    return list;
  }

  @override
  Future<Map<String, Object?>> draftAgain(String workspaceId, String invoiceId) async {
    drafted.add(invoiceId);
    if (refusal case final error?) throw error;
    return {'draft_id': 'draft-1', 'revision': 1, 'lines': const <Object?>[], 'customer': 'mem-1', 'day': '2026-12-28', 'due': '2027-01-11', 'reference': '', 'order': ''};
  }
}

/// The form of the stock, which only notes what it was asked to take back.
class _Back implements GoodsBackSeam {
  final taken = <List<String>>[];

  @override
  bool offered(WidgetRef ref) => ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageStock);

  @override
  Future<bool> takeBack(BuildContext context, WidgetRef ref, {required String workspaceId, required List<String> movementIds}) async {
    taken.add(movementIds);
    return true;
  }
}

/// Lets the reads answer and what they open follow.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late _Port port;
  late _Back back;
  setUp(() {
    port = _Port();
    back = _Back();
  });

  /// The list of one customer, read by a person who holds [held].
  Future<void> pump(WidgetTester tester, {Set<WorkspacePermission> held = const {WorkspacePermission.issueInvoices, WorkspacePermission.manageStock}}) async {
    await pumpApp(
      tester,
      const Scaffold(body: SingleChildScrollView(child: GoodsWithCustomerSection(workspaceId: 'ws-1', customerId: 'mem-1'))),
      size: const Size(390, 844),
      overrides: replacingOverrides(standardTestOverrides(), [
        goodsWithCustomerPortProvider.overrideWithValue(port),
        goodsBackSeamProvider.overrideWithValue(back),
        myPermissionsProvider.overrideWithValue(held),
      ]),
    );
    await _settle(tester);
  }

  testWidgets('what the customer keeps stands with its amount, its day and its invoice', (tester) async {
    await pump(tester);
    expect(find.text(_en.goodsWithCustomerTitle), findsOneWidget);
    expect(find.text('Desk lamp · 2 pc'), findsOneWidget);
    expect(find.textContaining('INV-7'), findsOneWidget);
    expect(find.byKey(_again), findsOneWidget);
    expect(find.byKey(_back), findsOneWidget);
  });

  testWidgets('the list carries the help symbol of its guide section', (tester) async {
    await pump(tester);
    final help = tester.widget<HelpDot>(find.byType(HelpDot));
    expect(help.anchor, 'user.money.invoices.goods-cancelled');
  });

  testWidgets('without goods, and on a server of before, nothing stands there', (tester) async {
    port.list = const <GoodsWithCustomer>[];
    await pump(tester);
    expect(find.text(_en.goodsWithCustomerTitle), findsNothing);
    port.list = null;
    await pump(tester);
    expect(find.text(_en.goodsWithCustomerTitle), findsNothing);
  });

  testWidgets('a list that could not be read says so and is read again', (tester) async {
    port.unread = Exception('no answer');
    await pump(tester);
    expect(find.byKey(const ValueKey('goods-with-customer-failed')), findsOneWidget);
    port.unread = null;
    await tester.tap(find.byKey(const ValueKey('goods-with-customer-retry')));
    await _settle(tester);
    expect(find.text('Desk lamp · 2 pc'), findsOneWidget);
  });

  testWidgets('who may neither invoice nor receive reads the list without its buttons', (tester) async {
    await pump(tester, held: const {WorkspacePermission.viewFinances});
    expect(find.text('Desk lamp · 2 pc'), findsOneWidget);
    expect(find.byKey(_again), findsNothing);
    expect(find.byKey(_back), findsNothing);
  });

  testWidgets('invoice again opens the draft of that invoice, and the list is read again', (tester) async {
    await pump(tester);
    final before = port.reads;
    await tester.tap(find.byKey(_again));
    await _settle(tester);
    expect(port.drafted, ['inv-1']);
    expect(find.byType(StandaloneInvoiceScreen), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await _settle(tester);
    expect(port.reads, greaterThan(before));
  });

  testWidgets('goods that are no longer there are said in their own words, and the list is read again', (tester) async {
    port.refusal = const PostgrestException(message: 'no goods of this invoice are with the customer', code: DkCode.dki04, details: '{"reason": "goods_not_out"}');
    await pump(tester);
    final before = port.reads;
    await tester.tap(find.byKey(_again));
    await _settle(tester);
    expect(find.text(_en.goodsNotOut), findsOneWidget);
    expect(port.reads, greaterThan(before));
  });

  testWidgets('a lost connection is said as one, and says nothing about the goods', (tester) async {
    port.refusal = const SocketException('gone');
    await pump(tester);
    await tester.tap(find.byKey(_again));
    await _settle(tester);
    expect(find.text(_en.goodsNotOut), findsNothing);
    expect(find.text(_en.errorConnectionLost), findsOneWidget);
  });

  testWidgets('any other failure has the usual words', (tester) async {
    port.refusal = Exception('unknown');
    await pump(tester);
    await tester.tap(find.byKey(_again));
    await _settle(tester);
    expect(find.text(_en.goodsNotOut), findsNothing);
    expect(find.text(_en.goodsAgainFailed), findsOneWidget);
  });

  testWidgets('received back takes the movements of the line, and the list is read again', (tester) async {
    await pump(tester);
    final before = port.reads;
    await tester.tap(find.byKey(_back));
    await _settle(tester);
    expect(back.taken, [
      ['m-1'],
    ]);
    expect(port.reads, greaterThan(before));
  });
}
