// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A movement of the bank that pays invoices of several customers, as the app reads it: the customer and the payment of
// each part, what is free on the movement, whether it is still to do, the words of the refusal that names whose payment
// a movement is, and what a filmed page may show of it.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/features/money/domain/bank/bank_match.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/presentation/money_refusal_words.dart';
import 'package:deskilo/features/money/providers/recorded_bank_lines.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Money in of 245.00 as the server sends it, with [more].
StoredBankLine _line(Map<String, Object?> more) => StoredBankLine.fromJson({
  'id': 'l1',
  'position': 1,
  'booking_date': '2026-10-21',
  'value_date': '2026-10-21',
  'amount_cents': 24500,
  'currency': 'EUR',
  'status': 'recorded',
  ...more,
})!;

/// 160.00 of Ada and 75.00 of Ben, 10.00 free on the movement.
final _spread = _line({
  'allocations': [
    {'invoice_id': 'a', 'number': 'A1', 'amount_cents': 16000, 'member_id': 'm-ada', 'customer': 'Ada', 'receipt_id': 'p1'},
    {'invoice_id': 'b', 'number': 'B1', 'amount_cents': 7500, 'member_id': 'm-ben', 'customer': 'Ben', 'receipt_id': 'p2'},
  ],
  'credit_left_cents': 0,
  'left_on_line_cents': 1000,
});

void main() {
  test('each part names its customer and the payment it is of, and the movement what is free on it', () {
    expect(_spread.allocations.map((a) => (a.number, a.memberId, a.customer, a.receiptId)), [
      ('A1', 'm-ada', 'Ada', 'p1'),
      ('B1', 'm-ben', 'Ben', 'p2'),
    ]);
    expect(_spread.leftOnLineCents, 1000);
    expect(_spread.spentElsewhereCents, 0, reason: 'what is free on the movement was not spent elsewhere');
    expect(_spread.copyWith(allocated: (parts: const [], creditLeft: 0, leftOnLine: 24500)).leftOnLineCents, 24500);
    expect(_spread.copyWith().leftOnLineCents, 1000);
  });

  test('a movement with something free on it is to do, one with nothing left is not', () {
    expect(_spread.isToDo, isTrue);
    expect(_line({'left_on_line_cents': 0}).isToDo, isFalse, reason: 'the rest is a credit of its customer');
    expect(_line({'status': 'matched', 'left_on_line_cents': 0}).isToDo, isFalse);
    expect(_line({'status': 'open', 'left_on_line_cents': 24500}).isToDo, isTrue);
    expect(_line({'status': 'review'}).isToDo, isTrue);
  });

  test('a server that sends neither customer nor what is free reads as before', () {
    final line = _line({
      'allocations': [
        {'invoice_id': 'a', 'number': 'A1', 'amount_cents': 16000},
      ],
      'credit_left_cents': 8500,
    });
    expect((line.allocations.single.customer, line.allocations.single.receiptId), ('', null));
    expect((line.leftOnLineCents, line.spentElsewhereCents, line.isToDo), (0, 0, false));
    expect(_line({'amount_cents': -500, 'left_on_line_cents': null}).leftOnLineCents, 0, reason: 'money out');
  });

  test('a movement recorded for one customer says whose payment it is, in every language', () {
    registerMoneyRefusals();
    final first = <String>{};
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      String words(String? details) => FeatureRefusals.wordsFor(l10n, DkCode.dkb04, details) ?? '';
      final named = words('{"reason": "recorded_for", "member_id": "m-ada", "customer": "Ada"}');
      final nameless = words('{"reason": "recorded_for", "member_id": "m-ada", "customer": ""}');
      expect(named, contains('Ada'), reason: '$locale');
      expect(nameless, isNot(anyOf(isEmpty, named, l10n.refusalBankMatchBeyondLink)), reason: '$locale');
      for (final other in [null, '{"reason": "something else"}', 'no json']) {
        expect(words(other), l10n.refusalBankMatchBeyondLink, reason: '$locale: every other refusal of the code');
      }
      first.add(named);
    }
    expect(first, hasLength(AppLocalizations.supportedLocales.length));
    expect(
      FeatureRefusals.wordsFor(
        lookupAppLocalizations(AppLocalizations.supportedLocales.firstWhere((l) => l.languageCode == 'en')),
        DkCode.dkb04,
        '{"reason": "recorded_for", "customer": "Ada"}',
      ),
      'This payment is recorded for Ada. Take it back first.',
    );
  });

  test('a filmed page shows no customer of a part by name, and still what is free', () {
    final shown = recordingBankWork(BankWorkList.matched([BankWorkItem(_spread, const [], null)], const [])).items.single.line;
    expect(shown.allocations.map((a) => a.customer), isNot(anyElement(anyOf('Ada', 'Ben', ''))));
    expect(shown.allocations.map((a) => (a.memberId, a.receiptId)), [('m-ada', 'p1'), ('m-ben', 'p2')]);
    expect(shown.leftOnLineCents, 1000);
  });
}
