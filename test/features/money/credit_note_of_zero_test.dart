// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A credit note with a total of zero is a credit note in a person's own finances: goods given back together with the line
// that took their deposit off can cancel out. The list, its filter, what is to pay and the activity all tell it by the same
// rule, an invoice of zero stays an invoice, and an answer of an older server is told by its amount.
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/ui/me_kit/me_says.dart' show MeHeading;
import 'package:deskilo/features/money/domain/account_activity.dart';
import 'package:deskilo/features/money/domain/finance_filter.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/finance_selection.dart';
import 'package:deskilo/features/money/presentation/screens/account_activity_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/my_finances_screen.dart' show show;

/// A document as my_finance_overview_v2 answers it; an older server sends no [credits].
Map<String, dynamic> _document(String number, int total, {bool? credits, String access = 'member'}) => {
  'id': number,
  'workspace_id': 'ws-1',
  'workspace_name': 'Office A',
  'workspace_timezone': 'Europe/Paris',
  'financial_subject_id': 'member-1',
  'access': access,
  'credits_invoice': ?credits,
  'number': number,
  'issued_at': '2026-09-01T10:00:00Z',
  'due_on': '2026-09-10',
  'total_cents': total,
  'currency': 'EUR',
  'state': 'open',
  'still_due_cents': total > 0 ? total : 0,
  'awaiting_cents': 0,
  'payable': total > 0,
};

/// What the server answers for [documents], read on this installation.
FinanceOverview _overview(List<Map<String, dynamic>> documents) =>
    FinanceOverview.fromJson({'invoices': documents, 'reminders': const <Object>[]}).onInstallation('here');

/// A row of the activity as my_financial_activity_v2 answers it.
AccountActivity _row(String reference, int cents, {String status = 'issued', bool? credits}) => AccountActivity.fromJson({
  'id': reference,
  'workspace_id': 'ws-1',
  'workspace_name': 'Office A',
  'occurred_at': '2026-09-01T10:00:00Z',
  'reference': reference,
  'description': 'Goods',
  'currency': 'EUR',
  'status': status,
  'amount_cents': cents,
  'credits_invoice': credits,
});

/// The four documents a person can tell apart, as a server of today answers them.
final _all = [
  _document('ORDINARY', 5000, credits: false),
  _document('ZERO-INVOICE', 0, credits: false),
  _document('CREDIT-BELOW', -2000, credits: true),
  _document('CREDIT-ZERO', 0, credits: true),
];

void main() {
  test('the filter keeps a credit note of zero under the credit notes and an invoice of zero under the invoices', () {
    final overview = _overview(_all);
    List<String> kept(FinanceDocType type) =>
        [for (final i in FinanceFilter(type: type).apply(overview).invoices) i.number];

    expect(kept(FinanceDocType.creditNote), ['CREDIT-BELOW', 'CREDIT-ZERO']);
    expect(kept(FinanceDocType.invoice), ['ORDINARY', 'ZERO-INVOICE']);
  });

  test('a credit note of zero is nothing to pay, never late and cannot be selected', () {
    final overview = _overview(_all);
    final note = overview.invoices.singleWhere((i) => i.number == 'CREDIT-ZERO');

    expect([for (final i in overview.payable) i.number], ['ORDINARY']);
    expect(overview.owedByCurrency, {'EUR': 5000});
    expect(note.isCreditNote, isTrue, reason: 'and reading it on an installation keeps what it is');
    expect(note.overdueAt(DateTime.utc(2027)), isFalse);
    expect(FinanceSelection.selectable(note), isFalse);
  });

  test('one read through an access to the invoices is a credit note too', () {
    final billed = _overview([_document('HELD', 0, credits: true, access: 'billing_grant')]).billed.single;
    expect((billed.billingOnly, billed.isCreditNote), (true, true));
  });

  test('an older server does not say it: the amount decides', () {
    final overview = _overview([_document('BELOW', -2000), _document('ZERO', 0), _document('ABOVE', 5000)]);
    expect({for (final i in overview.invoices) i.number: i.isCreditNote}, {'BELOW': true, 'ZERO': false, 'ABOVE': false});
  });

  testWidgets('the list names it a credit note, with its sign, among the settled documents', (tester) async {
    await show(tester, _overview([_document('CREDIT-ZERO', 0, credits: true)]));
    for (final heading in ['Your credit', 'To pay', 'Being validated']) {
      expect(find.widgetWithText(MeHeading, heading), findsNothing, reason: 'nothing is open on it');
    }
    await tester.tap(find.byKey(const ValueKey('finances-tab-paid')));
    await tester.pumpAndSettle();

    final entry = find.byKey(const ValueKey('finances-invoice-CREDIT-ZERO'));
    expect(find.descendant(of: entry, matching: find.text('Credit note · Taken off the invoice')), findsOneWidget);
    expect(find.descendant(of: entry, matching: find.byIcon(Icons.undo_rounded)), findsOneWidget);
  });

  testWidgets('the list goes on calling an invoice of zero an invoice', (tester) async {
    await show(tester, _overview([_document('ZERO-INVOICE', 0, credits: false)]));

    final entry = find.byKey(const ValueKey('finances-invoice-ZERO-INVOICE'));
    expect(find.descendant(of: entry, matching: find.text('Invoice · Unpaid')), findsOneWidget);
    expect(find.descendant(of: entry, matching: find.byIcon(Icons.undo_rounded)), findsNothing);
    expect(find.widgetWithText(MeHeading, 'Your credit'), findsNothing);
  });

  testWidgets('the activity names a credit note, and nothing else, a credit note', (tester) async {
    final rows = [
      _row('CREDIT-ZERO', 0, credits: true),
      _row('CREDIT-VOIDED', -100, status: 'voided', credits: true),
      _row('CREDIT-GROUPED', -200, status: 'regrouped', credits: true),
      _row('CREDIT-OLD', -300),
      _row('ZERO-INVOICE', 0, credits: false),
      _row('PAID-BACK', -400, status: 'reversed'),
    ];
    await tester.binding.setSurfaceSize(const Size(500, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(
      tester,
      const AccountActivityScreen(),
      overrides: standardTestOverrides(
        auth: FakeAuthRepository.signedIn(),
        accountActivity: FakeAccountActivityRepository(deriveRows: (_) => rows),
      ),
    );
    await tester.pumpAndSettle();

    void says(String reference, String words) =>
        expect(find.textContaining('$reference · Goods · $words'), findsOneWidget, reason: reference);
    says('CREDIT-ZERO', 'Credit note issued');
    says('CREDIT-VOIDED', 'Credit note voided');
    says('CREDIT-GROUPED', 'Credit note · Included in a settlement invoice');
    says('CREDIT-OLD', 'Credit note issued');
    says('ZERO-INVOICE', 'Invoice issued');
    expect(find.textContaining('Credit note'), findsNWidgets(4), reason: 'a payment is no document');
  });
}
