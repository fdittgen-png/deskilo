// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Card sales the bank paid, in every file that is written from the entries of
// the books: the bank holds what arrived, the charge is a cost, the sales are
// what was sold, each once; what has not arrived stays on the card receipts.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accounting_format.dart';
import 'package:deskilo/features/money/domain/accounting_journals.dart';
import 'package:deskilo/features/money/domain/bc_journal_xlsx.dart';
import 'package:deskilo/features/money/presentation/posting_kind_labels.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show AccountMapValue;
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/datev_test_requests.dart';
import 'support/till_cards_postings.dart';

/// The words the files are written with here.
final _l = lookupAppLocalizations(const Locale('en'));

/// The days sold and the payouts.
final _postings = tillCardsPostings();

/// The minor units of [text], written with a point or a comma; an empty cell
/// is nothing.
int _minor(String text) => text.isEmpty ? 0 : (double.parse(text.replaceAll(',', '.')) * 100).round();

/// What each account holds after [rows] of (account, amount).
Map<String, int> _held(Iterable<(String, int)> rows) {
  final held = <String, int>{};
  for (final (account, amount) in rows) {
    held[account] = (held[account] ?? 0) + amount;
  }
  return held;
}

/// 725.63 and 450.00 arrived, 4.37 is the charge, 150.00 is still to come.
const _money = {'1200': 72563 + 45000, '1360': 15000, '4970': 437};

/// The three days as they were sold, whatever the bank paid.
const _expected = {..._money, '8400': -111764, '1776': -21236};

/// The book of a business in [profile]'s country with all entries.
SafTFinancialRequest _safT(SafTFinancialProfile profile) {
  final seller = InvoiceParty(
    name: 'Salon', street: 'Hauptstrasse 5', city: 'Esch', postalCode: '4002',
    country: profile.country.isEmpty ? 'LU' : profile.country, legalId: 'B123456', vatId: 'LU12345678',
  );
  SafTFinancialRequest request(Map<String, AccountMapValue> confirmed) => SafTFinancialRequest(
    profile: profile,
    period: FiscalYear(DateTime(2026), DateTime(2026, 12, 31)),
    postings: _postings,
    opening: const [],
    accountNames: tillCardsAccounts,
    accountTypes: tillCardsAccountTypes,
    parties: const {},
    partyDetails: safTPartyDetails(parties: const {}, invoices: const [], suppliers: const [], seller: seller),
    company: seller,
    companyIban: 'DK5000400440116243',
    contact: const SafTContact(firstName: 'Ana', lastName: 'Muller', phone: '+352 1'),
    currency: 'EUR',
    softwareVersion: '1',
    createdAt: DateTime(2027),
    reference: ActiveTaxReference.current,
    profitBasis: 'Bilanzierer',
    industryCode: '6820',
    taxNumber: '12 345/6789',
    smallBusiness: false,
    confirmedStandards: confirmed,
  );
  if (profile != SafTFinancialProfile.austria) return request(const {});
  return request({
    for (final s in safTStandardSuggestions(request(const {}))) s.code: ?s.suggestion,
  });
}

void main() {
  test('every entry is read, balanced, and named in words with its day', () {
    expect(_postings.every((p) => p.balanced), isTrue);
    expect([
      for (final p in _postings)
        if (p.kind == PostingKind.tillCards) postingText(_l, p),
    ], ['Z-2026-1', '2026-12-13', 'Z-2026-2'].map((n) => '$n ${_l.acctKindTillCards}'));
  });

  test('DATEV: the bank holds what arrived, and the charge is written once', () {
    final package = buildDatevPackage(
      DatevPackageRequest(
        request: datevTestRequest(),
        bookProfiles: const [],
        closed: (from, to) => false,
        memberSequence: NumberSequence.defaultsFor('member'),
        debtorBase: 10000,
        purchases: DatevPurchases(creditorBase: 70000, postings: _postings),
      ),
    );
    expect(package.problems, isEmpty);
    final rows = [
      for (final MapEntry(:key, :value) in package.files.entries)
        if (key.startsWith('EXTF_Buchungsstapel_'))
          for (final r in datevTestParse(value).rows)
            if (r.any((f) => f.contains('Kassentag') || f.contains('Kartenzahlungen Bank') || f.contains('Kosten Bankbewegung'))) (key, r),
    ];
    final held = _held([
      for (final (_, r) in rows)
        for (final (account, sign) in [(r[6], 1), (r[7], -1)])
          (account, _minor(r[0]) * sign * (r[1].contains('S') ? 1 : -1)),
    ]);
    expect(held, {..._money, '8400': -133000}, reason: 'the sales stand gross on their automatic account');
    expect({
      for (final (file, r) in rows)
        if (!r.any((f) => f.contains('Kassentag'))) file,
    }.single, contains('bank'));
  });

  test('FEC: each account with its amount, the day beside the takings', () {
    final fec = buildFecFromPostings(
      _postings,
      accountNames: tillCardsAccounts,
      parties: const {},
      partyRule: accountingTargets.firstWhere((t) => t.id == 'fec').customerIdRule,
      journals: accountingJournalsOf(const {}),
    );
    expect(fec.blockers, isEmpty);
    final rows = [for (final r in fec.file.split(RegExp(r'\r?\n')).skip(1)) if (r.isNotEmpty) r.split('\t')];
    expect(_held([for (final r in rows) (r[4], _minor(r[11]) - _minor(r[12]))]), _expected);
    expect({for (final r in rows) r[10]}, containsAll([
      'Encaissements par carte en banque Z-2026-1',
      'Encaissements par carte en banque 2026-12-13',
      "Charge d'un mouvement bancaire REF1",
    ]));
  });

  test('CSV journal: each account with its amount', () {
    final csv = buildGenericJournalCsv(
      AccountingInterchangeV1.fromPostings(
        book: const InterchangeBook(issuerSiteId: 's', profileId: 'p', revision: 1, functionalCurrency: 'EUR'),
        period: FiscalYear(DateTime(2026), DateTime(2026, 12, 31)),
        postings: _postings,
        parties: const {},
      ),
    );
    final [head, ...rows] = [
      for (final r in csv.split('\r\n'))
        if (r.isNotEmpty) r.replaceAll('"', '').split(','),
    ];
    final (d, c) = (head.indexOf('Debit'), head.indexOf('Credit'));
    int account(List<String> row) => row.indexWhere(tillCardsAccounts.containsKey);
    expect(_held([for (final r in rows) (r[account(r)], _minor(r[d]) - _minor(r[c]))]), _expected);
  });

  test('Swiss journal: one row for each day paid and one for the charge', () {
    final journal = swissJournalOf(
      _postings.where((p) => p.kind != PostingKind.tillDay).toList(),
      reference: ActiveTaxReference.current,
      kindText: (k) => postingKindLabel(_l, k),
      tillText: (p) => postingTillText(_l, p),
      parties: const {},
    );
    expect([for (final r in journal.rows) (r.debit, r.credit, r.amount.minor)], [
      ('1200', '1360', 42000), ('1200', '1360', 31000), ('4970', '1200', 437), ('1200', '1360', 45000),
    ]);
  });

  test('Sage 50, Sage 50 Canada and the sheet of Business Central: nothing is missing and nothing is doubled', () {
    final trail = sageRowsOfPostings(
      tillCardsPostings(currency: 'GBP'),
      book: (
        accounts: SageAccounts(reference: ActiveTaxReference.current),
        customers: const SageCustomers(memberNumbers: {}, sellerCountry: 'GB'),
        baseCurrency: 'GBP',
      ),
      parties: const {},
      documents: const {},
      kindText: (k) => postingKindLabel(_l, k),
      tillText: (p) => postingTillText(_l, p),
    );
    expect(trail.blockers, isEmpty);
    expect(_held([for (final r in trail.rows) (r.nominal, r.type == 'JD' ? r.netMinor : -r.netMinor)]), _expected);
    final canada = buildSage50CaJournal(
      tillCardsPostings(currency: 'CAD'),
      comment: (p) => postingText(_l, p),
      split: (posting, line, baseMinor) => const [],
    ) as Sage50CaFile;
    expect(_held([
      for (final r in canada.content.split('\r\n'))
        if (RegExp(r'^\d{4},').hasMatch(r)) (r.split(',').first, _minor(r.split(',').last)),
    ]), _expected);
    final sheet = buildBcJournalXlsx(
      _postings,
      vatProductGroups: bcDefaultVatGroups(_postings),
      description: (p) => postingText(_l, p),
    ) as BcJournalFile;
    expect(_held([
      for (final r in sheet.table.skip(1))
        (r.map((v) => '$v').firstWhere(tillCardsAccounts.containsKey), ((r[7]! as XlsxAmount).value * 100).round()),
    ]), _expected);
  });

  for (final profile in SafTFinancialProfile.values) {
    test('SAF-T ${profile.name}: a balanced file with every entry once, or what stops it is named', () {
      switch (buildSafTFinancial(_safT(profile))) {
        case SafTFinancialRefused(:final gaps):
          expect({for (final g in gaps) (g.kind, g.subject)}, _stops[profile]);
        case SafTFinancialFile(:final xml):
          expect(_stops[profile], isNull);
          int total(String tag) => [
            for (final m in RegExp('<(?:\\w+:)?$tag>([0-9.]+)<').allMatches(xml)) _minor(m.group(1)!),
          ].fold(0, (s, a) => s + a);
          // the three days, what was paid of them, and the charge
          expect((total('TotalDebit'), total('TotalCredit')), (133000 + 118000 + 437, 133000 + 118000 + 437));
      }
    });
  }
}

/// What stops a file, by profile; a profile that is not here makes one. As for a
/// closed day of the till: the list of Luxembourg has no account for card
/// receipts, and the Polish facts are typed by the person.
const _stops = {
  SafTFinancialProfile.luxembourg: {(SafTGapKind.standardAccount, '1360 Card receipts')},
  SafTFinancialProfile.poland: {(SafTGapKind.polishFact, '')},
};
