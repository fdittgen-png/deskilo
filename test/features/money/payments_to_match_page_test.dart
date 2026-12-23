// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A customer's payments to match are a page with an address of their own, in the whole app on a phone and at the desk:
// opened from the customer's one action, from the address alone and from the reminder queue; left with Back to where the
// person was; refused without the right; and still there, saying that nothing is left, after the last payment is matched.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/customer_statement.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/presentation/invoicing/payments_to_match_screen.dart';
import 'package:deskilo/features/money/presentation/invoicing/reminder_queue_screen.dart';
import 'package:deskilo/features/money/providers/customer_statement_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';

/// The address of the payments of the customer who paid.
const _address = '/invoices/to-match/member-1';

/// A phone and a desk.
const _sizes = [Size(390, 844), Size(1440, 900)];

Finder _key(String k) => find.byKey(ValueKey(k));

/// The words of the empty page.
const _nothingLeft = 'No payment is waiting for an invoice.';

/// The statement of a customer who holds [_held] of the business that no invoice has taken.
class _Statements implements CustomerStatementReader {
  const _Statements(this._held);

  final int _held;

  @override
  Future<CustomerStatementPeriod> period(String workspaceId, String memberId, DateTime from, DateTime to) async =>
      CustomerStatementPeriod(memberId: memberId, from: from, to: to);

  @override
  Future<CustomerStatement> read(String workspaceId, String memberId, DateTime asOf) async => CustomerStatement(
    memberId: memberId,
    asOf: asOf,
    currencies: statementCurrencies(
      lines: const {},
      credits: {
        'EUR': [StatementCredit(ledgerId: 'p1', leftCents: _held)],
      },
    ),
  );
}

/// The running app with the invoice and the payment of [_pump].
typedef _App = ({GoRouter router, String invoice, String payment});

/// The app over one business whose customer has an invoice long due and a payment of the same amount nobody assigned,
/// opened at [path] by a person holding [rights] (every right by default).
Future<_App> _pump(
  WidgetTester tester, {
  required String path,
  Size size = const Size(390, 844),
  Set<WorkspacePermission>? rights,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney()..dunningRules = const DunningRules();
  final id = await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: 'member-1', period: kTestPeriod);
  final at = money.invoices.indexWhere((i) => i.id == id);
  money.invoices[at] = money.invoices[at].copyWith(issuedAt: DateTime(2026, 2, 10), dueOn: DateTime(2026, 3, 10));
  // another customer owes as long and paid nothing, so there is a reminder to share
  final other = await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: 'member-2', period: kTestPeriod);
  final beside = money.invoices.indexWhere((i) => i.id == other);
  money.invoices[beside] = money.invoices[beside].copyWith(issuedAt: DateTime(2026, 2, 10), dueOn: DateTime(2026, 3, 10));
  final payment = money.seedPayment('member-1', money.invoices[at].totalCents);
  // everything is on but the recording, which shows invented names
  final features = {...WorkspaceFeature.values}..remove(WorkspaceFeature.recordingPrivacy);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          money: money,
          clock: FixedClock(DateTime(2026, 6, 15, 12)),
          workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {for (final f in features) f.name: true}),
        ),
        customerStatementReaderProvider.overrideWithValue(_Statements(money.invoices[at].totalCents)),
        testReadyWorkspaceContext(),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        if (rights != null) myPermissionsProvider.overrideWithValue(rights),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final router = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider)..go(path);
  await tester.pumpAndSettle();
  return (router: router, invoice: id, payment: payment);
}

/// Presses the control named [key].
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// The platform's Back: the key of a phone, the button of a browser.
Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// The address of the page on top.
String _at(GoRouter router) => router.routerDelegate.state.uri.path;

void main() {
  for (final size in _sizes) {
    final width = '${size.width.toInt()} px';

    testWidgets('$width: the customer in the list opens it as a page, and Back returns to the list', (tester) async {
      final app = await _pump(tester, path: '/invoices', size: size);
      await _tap(tester, 'invoicing-customer-action-member-1');
      expect(_at(app.router), _address);
      expect(find.byType(PaymentsToMatchScreen), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      await _back(tester);
      expect(find.byType(PaymentsToMatchScreen), findsNothing);
      expect(_at(app.router), '/invoices');
    });

    testWidgets('$width: the page of the customer opens it, and Back returns to the customer', (tester) async {
      final app = await _pump(tester, path: '/invoices/customer/member-1', size: size);
      await _tap(tester, 'customer-page-action');
      expect(_at(app.router), _address);
      await _back(tester);
      expect(_at(app.router), '/invoices/customer/member-1');
      expect(_key('customer-page-action'), findsOneWidget);
    });

    testWidgets('$width: the address alone opens it, and its bar leads to the invoices', (tester) async {
      final app = await _pump(tester, path: _address, size: size);
      expect(find.byType(PaymentsToMatchScreen), findsOneWidget);
      expect(find.text('Payments to match'), findsOneWidget);
      expect(_key('payment-match-${app.payment}-${app.invoice}'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(PaymentsToMatchScreen), matching: find.byType(BackButton)));
      await tester.pumpAndSettle();
      expect(_at(app.router), '/invoices');
    });

    testWidgets('$width: after the last payment the page stays, and a screen reader hears that nothing is left', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = await _pump(tester, path: _address, size: size);
      await _tap(tester, 'payment-match-${app.payment}-${app.invoice}');
      expect(_at(app.router), _address);
      expect(_key('payment-match-empty'), findsOneWidget);
      expect(
        tester.getSemantics(find.text(_nothingLeft)),
        isSemantics(label: _nothingLeft, isLiveRegion: true),
        reason: 'the sentence is a node of its own, said when it appears',
      );
      semantics.dispose();
    });

    testWidgets('$width: from the reminder queue it is a page over the queue, and Back returns to that queue', (
      tester,
    ) async {
      final app = await _pump(tester, path: '/invoices', size: size);
      // on a phone the list of what is to do is folded under its cell
      if (_key('invoicing-summary-review-tap').evaluate().isNotEmpty) await _tap(tester, 'invoicing-summary-review-tap');
      await _tap(tester, 'invoicing-todo-shareReminders');
      final queue = tester.state(find.byType(ReminderQueueScreen));
      await _tap(tester, 'reminder-queue-match-member-1');
      expect(find.byType(PaymentsToMatchScreen), findsOneWidget);
      expect(find.byType(ReminderQueueScreen), findsNothing, reason: 'the page covers the queue');
      expect(find.byType(BackButton), findsOneWidget);
      await _back(tester);
      expect(find.byType(PaymentsToMatchScreen), findsNothing);
      expect(tester.state(find.byType(ReminderQueueScreen)), same(queue));
      expect(_at(app.router), '/invoices');
    });
  }

  testWidgets('a customer the reader has no invoice of is said in words', (tester) async {
    await _pump(tester, path: '/invoices/to-match/nobody');
    expect(_key('search-record-unreadable'), findsOneWidget);
    expect(find.byType(PaymentsToMatchScreen), findsNothing);
  });

  testWidgets('without the right to read the finances or to issue, the address does not open', (tester) async {
    final app = await _pump(tester, path: _address, rights: {WorkspacePermission.viewMyMoney});
    expect(_at(app.router), isNot(_address));
    expect(find.byType(PaymentsToMatchScreen), findsNothing);
  });
}
