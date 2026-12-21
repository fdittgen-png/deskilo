// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's customers table for each reader: the desk with a finance right sees what each customer holds, the late
// cancellations, the no-shows and the open amount, two currencies on two lines, never summed; a practitioner without
// one sees their own clients with the last visit only, and the columns they are not given are absent, not empty. On a
// phone the same customers are cards. The answer is read as the server gives it: an unknown scope is the narrower one.
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/sessions/domain/session_desk_customers.dart';
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:deskilo/features/sessions/presentation/session_customers_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/pump_app.dart';

final _clara = DeskCustomer(
  memberId: 'm-clara',
  name: 'Clara Petit',
  lastVisit: DateTime.utc(2026, 12, 13, 9),
  holdings: [
    DeskHolding(name: 'Ten classes', kind: SessionProductKind.sessionPass, sessionsLeft: 5, validUntil: DateTime(2027, 1, 19)),
  ],
  lateCancellations: 0,
  noShows: 0,
);
const _dora = DeskCustomer(memberId: 'm-dora', name: 'Dora Martin', holdings: [], lateCancellations: 1, noShows: 2);

/// Pumps the table for [answer], with [open] as the finance reader's open amounts (null: no finance right).
Future<void> _pump(WidgetTester tester, DeskCustomers answer, {Map<String, Map<String, int>>? open, Size size = const Size(1440, 900)}) async {
  SharedPreferences.setMockInitialValues({});
  await pumpApp(
    tester,
    Scaffold(body: DeskCustomersTable(read: AsyncData(answer), open: open, onRetry: () {})),
    size: size,
  );
  await tester.pumpAndSettle();
}

/// A column's header, as the table writes it.
Finder _header(String label) => find.text(label.toUpperCase());

String _money(WidgetTester tester, String currency, int minor) => ProviderScope.containerOf(
  tester.element(find.byType(DeskCustomersTable)),
).read(appFormatProvider).moneyIn(currency).formatMinor(minor);

void main() {
  testWidgets('the desk with a finance right: what each holds, the misses and the open amount per currency', (tester) async {
    await _pump(
      tester,
      DeskCustomers(scope: DeskCustomerScope.all, customers: [_clara, _dora]),
      open: {
        'm-dora': {'EUR': 1200, 'CHF': 4500},
      },
    );
    for (final header in ['Name', 'Holds', 'Until', 'Last visit', 'Late cancellations', 'No-shows', 'Open']) {
      expect(_header(header), findsOneWidget, reason: header);
    }
    expect(find.text('Ten classes: 5 sessions left'), findsOneWidget);
    expect(find.text('Nothing held'), findsOneWidget);
    expect(find.text('Not yet'), findsOneWidget, reason: 'Dora never came');
    // two currencies, two lines: nothing adds them
    expect(find.text(_money(tester, 'EUR', 1200)), findsOneWidget);
    expect(find.text(_money(tester, 'CHF', 4500)), findsOneWidget);
  });

  testWidgets('the desk without a finance right: no open amount column at all', (tester) async {
    await _pump(tester, DeskCustomers(scope: DeskCustomerScope.all, customers: [_clara, _dora]));
    expect(_header('Holds'), findsOneWidget);
    expect(_header('Open'), findsNothing);
    expect(find.text('With an open amount'), findsNothing);
  });

  testWidgets('a practitioner: their own clients, the last visit only, the desk\'s columns absent', (tester) async {
    const own = DeskCustomer(memberId: 'm-clara', name: 'Clara Petit');
    await _pump(tester, const DeskCustomers(scope: DeskCustomerScope.own, customers: [own]));
    expect(find.text('Clara Petit'), findsOneWidget);
    expect(_header('Last visit'), findsOneWidget);
    for (final absent in ['Holds', 'Until', 'Late cancellations', 'No-shows', 'Open']) {
      expect(_header(absent), findsNothing, reason: absent);
    }
    expect(find.text('Holding something'), findsNothing);
  });

  testWidgets('on a phone the customers are cards with what they hold and the last visit', (tester) async {
    await _pump(
      tester,
      DeskCustomers(scope: DeskCustomerScope.all, customers: [_clara, _dora]),
      size: const Size(390, 844),
    );
    expect(find.byKey(const ValueKey('session-customer-m-clara')), findsOneWidget);
    expect(find.textContaining('Ten classes: 5 sessions left'), findsOneWidget);
    expect(find.textContaining('Nothing held · Not yet'), findsOneWidget);
  });

  test('the answer as the server gives it: an unknown scope is the narrower one, absent figures stay absent', () {
    final read = DeskCustomers.fromJson(const {
      'scope': 'everything',
      'complete': false,
      'customers': [
        {'member_id': 'm-1', 'name': 'Clara Petit', 'has_account': false, 'last_visit': null},
        {
          'member_id': 'm-2',
          'name': 'Dora Martin',
          'has_account': true,
          'late_cancellations': 1,
          'no_shows': 2,
          'holdings': [
            {'name': 'Trial', 'kind': 'trial', 'state': 'active', 'sessions_left': 1, 'valid_until': '2027-01-31'},
            {'name': 'Ten', 'kind': 'session_pass', 'state': 'pending', 'valid_until': '2027-01-10', 'frozen_until': null},
            {'name': 'Monthly', 'kind': 'something_new', 'state': 'active'},
          ],
        },
      ],
    });
    expect(read.scope, DeskCustomerScope.own);
    expect(read.complete, isFalse);
    expect(read.customers.first.holdings, isNull);
    expect(read.customers.first.noShows, isNull);
    final dora = read.customers.last;
    expect(dora.hasAccount, isTrue);
    expect(dora.holdings!.map((h) => h.kind), [SessionProductKind.trial, SessionProductKind.sessionPass, null]);
    expect(dora.holdings![1].pending, isTrue);
    expect(dora.heldUntil, DateTime(2027, 1, 10), reason: 'the one that ends first');
    expect((dora.lateCancellations, dora.noShows), (1, 2));
  });
}
