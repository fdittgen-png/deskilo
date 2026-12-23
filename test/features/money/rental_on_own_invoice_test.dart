// SPDX-License-Identifier: AGPL-3.0-or-later
//
// My finances of a member who rented a place as a customer before: the rental is shown with the invoice it is on, outside
// the month's total. And the read behind it: the ledger with the invoice of each charge.
import 'dart:convert';

import 'package:deskilo/features/money/data/supabase_member_account_queries.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/presentation/widgets/bill_view.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../helpers/mock_providers.dart';
import '../../helpers/read_probe.dart';

/// A month with one service of 2.50 to pay, as the server counts it: without the rental.
const _month = Statement(
  period: '2026-05',
  subscriptionPct: 0,
  feeCents: 0,
  includedHalfDays: 0,
  openDays: 21,
  usedHalfDays: 0,
  extraHalfDays: 0,
  overageCents: 0,
  creditsCents: -250,
  balanceCents: -250,
);

/// A charge of May of [cents], on the invoice [number] of its own when named.
LedgerEntry _charge(String id, String text, int cents, {String? number}) => LedgerEntry(
  id: id,
  memberId: 'member-1',
  kind: LedgerKind.charge,
  category: LedgerCategory.service,
  amountCents: cents,
  description: text,
  period: '2026-05',
  createdAt: DateTime(2026, 5, 4),
  ownInvoiceNumber: number,
);

/// The queries on a server that answers each table with its rows of [tables], or refuses a table that is not there.
SupabaseMemberAccountQueries _serving(Map<String, List<Map<String, Object?>>> tables) {
  final client = SupabaseClient('http://localhost', 'key', httpClient: MockClient((request) async {
    final rows = tables[request.url.pathSegments.last];
    final first = (request.url.queryParameters['offset'] ?? '0') == '0';
    return http.Response(
      jsonEncode(rows == null ? {'message': 'no'} : (first ? rows : const <Object>[])),
      rows == null ? 500 : 200,
      headers: {'content-type': 'application/json'},
      request: request,
    );
  }));
  addTearDown(client.dispose);
  return SupabaseMemberAccountQueries(client);
}

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('an invoiced rental stands apart with its invoice (${width.toInt()} px)', (tester) async {
      await pumpStateScreen(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: BillView(
              statement: _month,
              ledger: [_charge('coffee', 'Coffee', 250), _charge('rent', 'Bureau 1', 4800, number: 'F-2026-0012')],
              pendingMoneyEvents: const [],
              currencyCode: 'EUR',
              memberId: 'member-1',
              nowPeriod: '2026-05',
            ),
          ),
        ),
        overrides: standardTestOverrides(),
        size: Size(width, 1400),
      );
      await tester.pumpAndSettle();
      final card = find.byKey(const ValueKey('bill-invoiced-separately'));
      Finder inCard(String text) => find.descendant(of: card, matching: find.text(text));
      expect(inCard('Bureau 1'), findsOneWidget);
      expect(inCard('On invoice F-2026-0012'), findsOneWidget);
      expect(inCard('€48.00'), findsOneWidget);
      expect(find.text('Bureau 1'), findsOneWidget, reason: 'it is not among the services too');
      expect(find.text('−€2.50'), findsWidgets, reason: 'the total of the services is the coffee');
      expect(find.textContaining('50.50'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a month without such a charge says nothing of it', (tester) async {
    await pumpStateScreen(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: BillView(
            statement: _month,
            ledger: [_charge('coffee', 'Coffee', 250)],
            pendingMoneyEvents: const [],
            currencyCode: 'EUR',
            memberId: 'member-1',
            nowPeriod: '2026-05',
          ),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bill-invoiced-separately')), findsNothing);
  });

  final entries = [
    for (final id in ['coffee', 'rent'])
      {
        'id': id,
        'member_id': 'member-1',
        'kind': 'charge',
        'category': 'service',
        'amount_cents': 4800,
        'description': id,
        'period': '2026-05',
        'created_at': '2026-05-04T00:00:00Z',
      },
  ];

  test('the ledger names the invoice of each charge that is on one', () async {
    final ledger = await _serving({
      'ledger_entries': entries,
      'reservation_charges': [
        {'id': 'c1', 'ledger_charge_id': 'rent', 'invoices': {'number': 'F-2026-0012'}},
      ],
    }).fetchLedger('member-1');
    expect({for (final e in ledger) e.id: e.ownInvoiceNumber}, {'coffee': null, 'rent': 'F-2026-0012'});
  });

  test('a ledger whose invoices cannot be read is not shown as if nothing were invoiced', () async {
    await expectLater(_serving({'ledger_entries': entries}).fetchLedger('member-1'), throwsA(anything));
  });
}
