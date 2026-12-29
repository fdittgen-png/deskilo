// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice paid at the till in a DATEV export: the cash goes to the drawer,
// the card to the card receipts, each once, and back the same way when the
// payment is taken back at the till. A payment that came to the bank stays
// the row it was.
import 'package:deskilo/features/money/domain/accounting_format.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/datev_test_requests.dart';
import 'support/seeded_export_year.dart';
import 'support/till_day_postings.dart';

/// The export of the seeded year whose books hold [postings], and [later] the
/// entries of the days after them.
DatevPackage _package(
  List<Posting> postings, {
  List<Posting> later = const [],
  Map<String, PostingParty> parties = const {},
}) => buildDatevPackage(
  DatevPackageRequest(
    request: datevTestRequest(),
    bookProfiles: const [],
    closed: (from, to) => false,
    memberSequence: NumberSequence.defaultsFor('member'),
    debtorBase: 10000,
    purchases: DatevPurchases(creditorBase: 70000, postings: postings, parties: parties),
    laterPayments: later,
  ),
);

/// The first invoice of the year that was paid, and its payment.
({Invoice invoice, MoneyMove money}) _paid() {
  for (final i in datevYear) {
    if (i.lines.any((l) => l.isMoneyIn)) continue;
    for (final m in moneyMovesOf(i, SeededExportYear.acceptanceMatches[i.id])) {
      if (!m.out && i.totalCents > 0) return (invoice: i, money: m);
    }
  }
  throw StateError('the seeded year has no paid invoice');
}

/// One entry of [kind] for the document [id] on [day], as the server writes it.
Posting _entry(String kind, String id, String number, DateTime day, List<Map<String, Object?>> lines) => PostingSet.fromJson({
  'postings': [
    {
      'journal': 'bank',
      'date': isoDay(day),
      'kind': kind,
      'document_id': id,
      'document_number': number,
      'currency': 'EUR',
      'lines': lines,
    },
  ],
  'blockers': const <Object?>[],
}).postings.single;

/// The payment of [_paid] taken at the till: 30.00 in cash, the rest by card.
Posting _atTheTill() {
  final (:invoice, :money) = _paid();
  return _entry('receipt', invoice.id, invoice.number, money.on, [
    tillLine('cash', '1000', 3000),
    tillLine('card_receipts', '1360', money.cents - 3000),
    tillLine('customers', '1400', -money.cents),
  ]);
}

/// Every row of the Buchungsstapel of [p] by the name of its file.
List<({String file, List<String> row})> _rows(DatevPackage p) => [
  for (final MapEntry(:key, :value) in p.files.entries)
    if (key.startsWith('EXTF_Buchungsstapel_'))
      for (final row in datevTestParse(value).rows) (file: key, row: row),
];

/// Amount, debit and credit of the rows of [p] whose text is [text].
List<(String, String, String)> _booked(DatevPackage p, String text) => [
  for (final r in _rows(p))
    if (r.row[13] == text) (r.row[0], r.row[6], r.row[7]),
];

void main() {
  final (:invoice, :money) = _paid();
  final text = 'Zahlung ${invoice.number}';
  String amount(int cents) => (cents / 100).toStringAsFixed(2).replaceAll('.', ',');

  test('an invoice paid at the till debits the drawer and the card receipts, once', () {
    final before = _package(const []);
    final done = _package([_atTheTill()]);
    expect(done.problems, isEmpty);
    final (_, bank, customer) = _booked(before, text).single;
    expect(_booked(done, text), [
      (amount(3000), '1000', customer),
      (amount(money.cents - 3000), '1360', customer),
    ]);
    expect(bank, isNot(anyOf('1000', '1360')));
    // In the same Stapel as a payment at the bank.
    expect({for (final r in _rows(done)) if (r.row[13] == text) r.file}, {for (final r in _rows(before)) if (r.row[13] == text) r.file});
    // Every other row is the one it was.
    List<String> others(DatevPackage p) => [for (final r in _rows(p)) if (r.row[13] != text) r.row.join(';')];
    expect(others(done), others(before));
  });

  test('a payment after the year of the books reads its entry from the days behind it', () {
    expect(_booked(_package(const [], later: [_atTheTill()]), text), hasLength(2));
    // Read twice, it is still one payment.
    expect(_booked(_package([_atTheTill()], later: [_atTheTill()]), text), hasLength(2));
  });

  test('a payment at the bank leaves the export the same to the byte', () {
    final atTheBank = _entry('receipt', invoice.id, invoice.number, money.on, [
      tillLine('bank', '1200', money.cents),
      tillLine('customers', '1400', -money.cents),
    ]);
    expect(_package([atTheBank]).files, _package(const []).files);
  });

  test('a payment taken back at the till stands on both of its days', () {
    final postings = [
      _entry('till_payment', invoice.id, 'T-9', DateTime(2026, 12, 12), [
        tillLine('cash', '1000', 5000),
        tillLine('customers', '1400', -5000),
      ]),
      _entry('till_payment_reversed', invoice.id, 'T-10', DateTime(2026, 12, 14), [
        tillLine('cash', '1000', -5000),
        tillLine('customers', '1400', 5000),
      ]),
    ];
    final done = _package(postings);
    expect(done.problems, isEmpty);
    final (_, _, customer) = _booked(done, text).single;
    expect(_booked(done, 'Kassenzahlung T-9'), [(amount(5000), '1000', customer)]);
    expect(_booked(done, 'Kassenzahlung zurückgenommen T-10'), [(amount(5000), customer, '1000')]);
  });

  test('a payment taken back for an invoice of another year finds its customer in the books', () {
    final reversed = _entry('till_payment_reversed', 'invoice-of-2025', 'T-11', DateTime(2026, 1, 5), [
      tillLine('card_receipts', '1360', -700),
      tillLine('customers', '1400', 700),
    ]);
    final done = _package(
      [reversed],
      parties: const {'invoice-of-2025': PostingParty(kind: 'customer', number: 'M-0077', name: 'Berta Klein')},
    );
    expect(done.problems, isEmpty);
    expect(_booked(done, 'Kassenzahlung zurückgenommen T-11'), [(amount(700), '10077', '1360')]);
    expect(done.files[datevStammdatenFileName], contains('Berta Klein'));
    expect(
      _package([reversed], parties: const {'invoice-of-2025': PostingParty(kind: 'customer', number: '', name: 'Berta Klein')}).problems,
      [isA<DatevMemberNumber>()],
    );
  });

  group('the Debitor of a customer no invoice of the year names', () {
    /// A payment of the invoice [id] taken back at the till, 7.00 by card.
    Posting back(String id, String number) => _entry('till_payment_reversed', id, number, DateTime(2026, 1, 5), [
      tillLine('card_receipts', '1360', -700),
      tillLine('customers', '1400', 700),
    ]);

    /// The customer [name] with the member number [number].
    PostingParty party(String number, String name) => PostingParty(kind: 'customer', number: number, name: name);

    /// The one clash that stops [done]: its Debitor and the names it is for.
    (String, String) clash(DatevPackage done) {
      expect(done.files, isEmpty);
      final problem = done.problems.single as DatevDebtorClash;
      return (problem.account, problem.members.join(', '));
    }

    test('stops the export where a member of the year holds it under another number', () {
      final done = _package([back('old', 'T-11')], parties: {'old': party('M-042', 'Berta Klein')});
      expect(clash(done), ('10042', 'Ana Kowalczyk, Berta Klein'));
    });

    test('stops the export where two such customers would share it', () {
      final done = _package(
        [back('old', 'T-11'), back('older', 'T-12')],
        parties: {'old': party('M-0077', 'Berta Klein'), 'older': party('M-077', 'Carl Groß')},
      );
      expect(clash(done), ('10077', 'Berta Klein, Carl Groß'));
    });

    test('stops the export where it is the one of the till customers', () {
      final done = _package(
        [...tillPostings(), back('old', 'T-11')],
        parties: {'old': party('M-0000', 'Berta Klein')},
      );
      expect(clash(done), ('10000', 'Berta Klein, Kassenkunden'));
    });

    test('is one Debitor for the same customer twice, and for a member of the year', () {
      final twice = _package(
        [back('old', 'T-11'), back('older', 'T-12'), back('member', 'T-13')],
        parties: {
          'old': party('M-0077', 'Berta Klein'),
          'older': party('M-0077', 'Berta Klein'),
          'member': party('M-0042', 'Ana Kowalczyk'),
        },
      );
      expect(twice.problems, isEmpty);
      expect(_booked(twice, 'Kassenzahlung zurückgenommen T-12'), [(amount(700), '10077', '1360')]);
      expect(_booked(twice, 'Kassenzahlung zurückgenommen T-13'), [(amount(700), '10042', '1360')]);
    });
  });
}
