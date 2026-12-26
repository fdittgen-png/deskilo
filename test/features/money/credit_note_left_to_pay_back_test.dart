// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How much of a credit note is still to be paid back, in a person's own finances: the list, the sums, the card of Me, the
// documents read for others and the file a person takes away say the same figure, the server's own. A credit note with
// nothing to be paid back is a settled one and adds nothing; a server that does not say the figure is never read as zero.
import 'dart:convert';

import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/ui/me_kit/me_says.dart' show MeHeading;
import 'package:deskilo/features/me/presentation/personal_overview_attention.dart' show MeMoneyCard;
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/own_finance_csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/my_finances_screen.dart' show show;

/// What a server says of a document beyond its amount: today's names [refundDue], the last one only what is still due, and
/// the oldest neither.
enum _Server { today, last, oldest }

/// A document as my_finance_overview_v2 answers it. Of a credit note [refundDue] is what is still to be paid back.
Map<String, dynamic> _document(
  String number,
  int total, {
  int refundDue = 0,
  int? stillDue,
  String state = 'open',
  int paid = 0,
  String currency = 'EUR',
  String business = 'Office A',
  String access = 'member',
  bool credits = false,
  _Server server = _Server.today,
}) => {
  'id': number,
  'workspace_id': 'ws-$business',
  'workspace_name': business,
  'workspace_timezone': 'Europe/Paris',
  'financial_subject_id': 'subject-$access',
  'access': access,
  'number': number,
  'issued_at': '2026-09-01T10:00:00Z',
  // the server keeps a term for a credit note too
  'due_on': '2026-09-10',
  'total_cents': total,
  'paid_cents': paid,
  'currency': currency,
  'state': state,
  if (server != _Server.oldest) ...{
    'still_due_cents': stillDue ?? (total > 0 && state == 'open' ? total : 0),
    'awaiting_cents': 0,
  },
  if (server == _Server.today) ...{
    'credits_invoice': total < 0 || credits,
    'refund_due_cents': total < 0 || credits ? refundDue : null,
  },
};

/// What the server answers for [documents], read on this installation.
FinanceOverview _overview(List<Map<String, dynamic>> documents) =>
    FinanceOverview.fromJson({'invoices': documents, 'reminders': const <Object>[]}).onInstallation('here');

/// An invoice of 100.00 that was paid, and the credit note of 20.00 on it.
final _paidBackDue = [
  _document('PAID', 10000, state: 'paid', paid: 10000),
  _document('NOTE', -2000, refundDue: 2000),
];

/// What the file a person takes away says is left of each document, by its number.
Map<String, String> _left(FinanceOverview overview) {
  final rows = const LineSplitter().convert(utf8.decode(ownFinanceCsv(overview))).skip(1).map((r) => r.split(','));
  return {for (final row in rows) row[0].replaceAll('"', ''): row[8]};
}

/// [overview] says that [owed] is to pay and [mine] is my credit, by currency.
void _sums(FinanceOverview overview, {Map<String, int> owed = const {}, Map<String, int> mine = const {}}) {
  expect(overview.owedByCurrency, owed, reason: 'to pay');
  expect(overview.inMyFavourByCurrency, mine, reason: 'my credit');
}

/// [overview] lists the documents [open] as open and [settled] as settled.
void _lists(FinanceOverview overview, {List<String> open = const [], List<String> settled = const []}) {
  expect(_numbers(overview.outstanding), open, reason: 'open');
  expect(_numbers(overview.paid), settled, reason: 'settled');
}

/// The numbers of [documents].
List<String> _numbers(Iterable<FinanceInvoice> documents) => [for (final i in documents) i.number];

/// Opens the page on [overview] in a window that is not read over a shoulder, so every amount is in plain sight.
Future<void> _open(WidgetTester tester, FinanceOverview overview, {bool settled = false}) async {
  await show(tester, overview);
  tester.view.physicalSize = const Size(1200, 1400);
  await tester.pumpAndSettle();
  if (!settled) return;
  await tester.tap(find.byKey(const ValueKey('finances-tab-paid')));
  await tester.pumpAndSettle();
}

/// The entry of document [number] says [words] and the amount [amount].
void _says(String number, String words, String amount) {
  final entry = find.byKey(ValueKey('finances-invoice-$number'));
  expect(find.descendant(of: entry, matching: find.text(words)), findsOneWidget, reason: '$number: $words');
  expect(find.descendant(of: entry, matching: find.textContaining(amount)), findsOneWidget, reason: '$number: $amount');
}

/// The amount of the sum [key].
String _sum(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  group('an invoice was paid, then credited in part', () {
    test('the credit note is open, counted, and in the file with what is to be paid back', () {
      final overview = _overview(_paidBackDue);
      _lists(overview, open: ['NOTE'], settled: ['PAID']);
      _sums(overview, mine: {'EUR': 2000});
      expect(_left(overview), {'PAID': '0.00', 'NOTE': '-20.00'});
    });

    testWidgets('the list and the sum in my favour say 20.00', (tester) async {
      await _open(tester, _overview(_paidBackDue));
      expect(find.widgetWithText(MeHeading, 'Your credit'), findsOneWidget);
      _says('NOTE', 'Credit note · Credit not used yet', '20.00');
      expect(_sum(tester, 'finances-credit-EUR'), contains('20.00'));
      expect(find.byKey(const ValueKey('finances-to-pay-EUR')), findsNothing);
    });

    testWidgets('so does the money on the overview of Me', (tester) async {
      await pumpApp(
        tester,
        const Scaffold(body: MeMoneyCard()),
        overrides: standardTestOverrides(
          auth: FakeAuthRepository.signedIn(),
          accountActivity: FakeAccountActivityRepository()..financeOverview = _overview(_paidBackDue),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('me-money-eye')));
      await tester.pumpAndSettle();
      final sum = find.byKey(const ValueKey('me-money-receive-EUR'));
      expect(find.descendant(of: sum, matching: find.textContaining('20.00')), findsOneWidget);
    });
  });

  group('an invoice nobody paid was credited in part', () {
    final documents = [_document('OPEN', 10000, stillDue: 8000), _document('NOTE', -2000)];

    test('80.00 is to pay and the credit note adds nothing', () {
      final overview = _overview(documents);
      _sums(overview, owed: {'EUR': 8000});
      _lists(overview, open: ['OPEN'], settled: ['NOTE']);
      expect(_left(overview), {'OPEN': '80.00', 'NOTE': '0.00'});
    });

    testWidgets('it stands among the settled ones with its own amount, taken off the invoice', (tester) async {
      await _open(tester, _overview(documents));
      expect(find.widgetWithText(MeHeading, 'Your credit'), findsNothing);
      expect(_sum(tester, 'finances-to-pay-EUR'), contains('80.00'));
      await tester.tap(find.byKey(const ValueKey('finances-tab-paid')));
      await tester.pumpAndSettle();
      _says('NOTE', 'Credit note · Taken off the invoice', '20.00');
    });
  });

  testWidgets('paid back in part: the rest is my credit', (tester) async {
    final overview = _overview([_document('NOTE', -2000, refundDue: 1500, state: 'refunded', paid: 500)]);
    _sums(overview, mine: {'EUR': 1500});
    expect(_left(overview), {'NOTE': '-15.00'});
    await _open(tester, overview);
    expect(find.widgetWithText(MeHeading, 'Your credit'), findsOneWidget);
    _says('NOTE', 'Credit note · Credit not used yet', '15.00');
    expect(_sum(tester, 'finances-credit-EUR'), contains('15.00'));
  });

  testWidgets('paid back in full: it is settled, with its own amount', (tester) async {
    final overview = _overview([_document('NOTE', -2000, state: 'refunded', paid: 2000)]);
    _sums(overview);
    _lists(overview, settled: ['NOTE']);
    expect(_left(overview), {'NOTE': '0.00'});
    await _open(tester, overview, settled: true);
    _says('NOTE', 'Credit note · Refunded', '20.00');
  });

  test('two credit notes on one invoice count each with its own rest', () {
    final both = _overview([_document('A', -2000, refundDue: 2000), _document('B', -3000, refundDue: 3000)]);
    _sums(both, mine: {'EUR': 5000});
    final one = _overview([_document('A', -2000), _document('B', -3000, refundDue: 3000)]);
    _sums(one, mine: {'EUR': 3000});
    _lists(one, open: ['B'], settled: ['A']);
  });

  test('two currencies are never added up', () {
    final overview = _overview([
      _document('EURO', -2000, refundDue: 2000),
      _document('POUNDS', -4000, refundDue: 4000, currency: 'GBP'),
      _document('FRANCS', 5000, currency: 'CHF'),
    ]);
    _sums(overview, owed: {'CHF': 5000}, mine: {'EUR': 2000, 'GBP': 4000});
  });

  test('what a business holds for me lowers what I owe that business, and no other one', () {
    final overview = _overview([
      _document('NOTE', -2000, refundDue: 1500, state: 'refunded', paid: 500),
      _document('SAME', 10000),
      _document('OTHER', 4000, business: 'Office B'),
      _document('OTHER-NOTE', -9000, refundDue: 9000, business: 'Office B'),
    ]);
    _sums(overview, owed: {'EUR': 8500}, mine: {'EUR': 5000});
  });

  testWidgets('a refund that waits for its approval is being validated, with the amount of the credit note', (tester) async {
    final overview = _overview([_document('NOTE', -2000, state: 'awaiting_validation', paid: 2000)]);
    _lists(overview, open: ['NOTE']);
    _sums(overview);
    expect(overview.beingValidatedByCurrency, isEmpty, reason: 'what I paid is validated there, not what I get back');
    await _open(tester, overview);
    _says('NOTE', 'Credit note · Payment being validated', '20.00');
    expect(find.byKey(const ValueKey('finances-credit-EUR')), findsNothing);
  });

  group('an older server', () {
    testWidgets('that does not say what is to be paid back: the amount of the credit note, not counted, and no word on it', (
      tester,
    ) async {
      final overview = _overview([_document('NOTE', -2000, server: _Server.last)]);
      _sums(overview);
      expect(_left(overview), {'NOTE': ''}, reason: 'an unknown figure is no zero');
      await _open(tester, overview);
      expect(find.widgetWithText(MeHeading, 'Your credit'), findsOneWidget);
      _says('NOTE', 'Credit note', '20.00');
      expect(find.byKey(const ValueKey('finances-credit-EUR')), findsNothing);
    });

    test('that says neither figure goes on counting a credit note whole until it is refunded', () {
      final overview = _overview([
        _document('NOTE', -2000, server: _Server.oldest),
        _document('BACK', -3000, state: 'refunded', server: _Server.oldest),
      ]);
      _sums(overview, mine: {'EUR': 2000});
      _lists(overview, open: ['NOTE'], settled: ['BACK']);
      expect(_left(overview), {'NOTE': '-20.00', 'BACK': '0.00'});
    });
  });

  group('the documents I read for others', () {
    Map<String, dynamic> held(String number, int total, {int refundDue = 0, _Server server = _Server.today, int? stillDue}) =>
        _document(number, total, refundDue: refundDue, server: server, stillDue: stillDue, access: 'billing_grant');

    test('count what is to be paid back, and nothing for a credit note that only lowered an invoice', () {
      Map<String, int> open(List<Map<String, dynamic>> documents) => _overview(documents).billedGroups.single.openByCurrency;
      expect(open([held('PAID-NOTE', -2000, refundDue: 2000)]), {'EUR': -2000});
      expect(open([held('OPEN', 10000, stillDue: 8000), held('NOTE', -2000)]), {'EUR': 8000});
      expect(open([held('NOTE', -2000)]), isEmpty);
      expect(open([held('NOTE', -2000, server: _Server.last)]), isEmpty);
    });

    testWidgets('say each credit note as my own list does', (tester) async {
      await _open(
        tester,
        _overview([
          held('DUE', -2000, refundDue: 1500),
          held('OFF', -3000),
          held('UNSAID', -4000, server: _Server.last),
        ]),
      );
      void says(String number, String words, String amount) {
        final entry = find.byKey(ValueKey('billed-invoice-$number'));
        expect(find.descendant(of: entry, matching: find.text(words)), findsOneWidget, reason: number);
        expect(find.descendant(of: entry, matching: find.textContaining(amount)), findsOneWidget, reason: number);
      }

      says('DUE', 'Credit not used yet', '15.00');
      says('OFF', 'Taken off the invoice', '30.00');
      says('UNSAID', 'Credit note', '40.00');
    });
  });
}
