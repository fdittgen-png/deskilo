// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till's money that is matched, in every file that is written from the
// entries of the books: 100.00 brought to the bank, and a bill of 35.00 paid
// from the drawer. Each entry is whole and on its accounts, and the bill never
// lies on the bank.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/generic_journal_export.dart';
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
import 'support/till_day_postings.dart';

/// The words the files are written with here.
final _l = lookupAppLocalizations(const Locale('en'));

/// Both entries.
final _postings = tillMoneyPostings();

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

/// What the two entries leave: the bank has what was brought, the supplier is
/// paid, and money in transit gave both.
const _expected = {'1200': 10000, '1590': -13500, '1600': 3500};

/// The book of a business in [profile]'s country with both entries.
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
    accountNames: tillMoneyAccounts,
    accountTypes: tillMoneyAccountTypes,
    parties: tillMoneyParties,
    partyDetails: safTPartyDetails(parties: tillMoneyParties, invoices: const [], suppliers: [
      Supplier(
        id: 'supplier-1', number: '1', name: 'Bakery', street: 'Marktplatz 1', postalCode: '4003', city: 'Esch',
        countryCode: seller.country, taxIdentifier: 'LU87654321',
      ),
    ], seller: seller),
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
    for (final s in safTStandardSuggestions(request(const {})))
      s.code: ?s.suggestion,
  });
}

void main() {
  test('both entries are read, balanced, and named in words', () {
    expect(_postings.map((p) => p.kind), [PostingKind.tillDeposit, PostingKind.supplierPayment]);
    expect(_postings.every((p) => p.balanced), isTrue);
    expect(_postings.first.kind.isTillSale, isFalse, reason: 'nobody bought anything');
    expect(postingText(_l, _postings.first), 'Z-2026-1 Till money at the bank');
  });

  test('DATEV: both entries, and the bill is not paid by the bank', () {
    final package = buildDatevPackage(
      DatevPackageRequest(
        request: datevTestRequest(),
        bookProfiles: const [],
        closed: (from, to) => false,
        memberSequence: NumberSequence.defaultsFor('member'),
        debtorBase: 10000,
        purchases: DatevPurchases(creditorBase: 70000, postings: _postings, parties: tillMoneyParties),
      ),
    );
    expect(package.problems, isEmpty);
    final rows = [
      for (final MapEntry(:key, :value) in package.files.entries)
        if (key.startsWith('EXTF_Buchungsstapel_'))
          for (final r in datevTestParse(value).rows)
            if (r.any((f) => f.contains('Bareinzahlung') || f.contains('Zahlung Lieferant'))) r,
    ];
    expect(rows, hasLength(2));
    final held = _held([
      for (final r in rows)
        for (final (account, sign) in [(r[6], 1), (r[7], -1)])
          (account, _minor(r[0]) * sign * (r[1].contains('S') ? 1 : -1)),
    ]);
    expect(held, {'1200': 10000, '1590': -13500, '70001': 3500});
  });

  test('FEC: both entries, balanced, each account with its amount', () {
    final fec = buildFecFromPostings(
      _postings,
      accountNames: tillMoneyAccounts,
      parties: tillMoneyParties,
      partyRule: accountingTargets.firstWhere((t) => t.id == 'fec').customerIdRule,
      journals: accountingJournalsOf(const {}),
    );
    expect(fec.blockers, isEmpty);
    final rows = [for (final r in fec.file.split(RegExp(r'\r?\n')).skip(1)) if (r.isNotEmpty) r.split('\t')];
    expect(_held([for (final r in rows) (r[4], _minor(r[11]) - _minor(r[12]))]), _expected);
    expect({for (final r in rows) r[10]}, contains(startsWith('Remise d’espèces en banque')));
  });

  test('CSV journal: both entries, each account with its amount', () {
    final csv = buildGenericJournalCsv(
      AccountingInterchangeV1.fromPostings(
        book: const InterchangeBook(issuerSiteId: 's', profileId: 'p', revision: 1, functionalCurrency: 'EUR'),
        period: FiscalYear(DateTime(2026), DateTime(2026, 12, 31)),
        postings: _postings,
        parties: tillMoneyParties,
      ),
    );
    final [head, ...rows] = [
      for (final r in csv.split('\r\n'))
        if (r.isNotEmpty) r.replaceAll('"', '').split(','),
    ];
    final (d, c) = (head.indexOf('Debit'), head.indexOf('Credit'));
    int account(List<String> row) => row.indexWhere(tillMoneyAccounts.containsKey);
    expect(_held([for (final r in rows) (r[account(r)], _minor(r[d]) - _minor(r[c]))]), _expected);
  });

  test('Swiss journal: one row for each entry, from account to account', () {
    final journal = swissJournalOf(
      _postings,
      reference: ActiveTaxReference.current,
      kindText: (k) => postingKindLabel(_l, k),
      tillText: (p) => postingTillText(_l, p),
      parties: tillMoneyParties,
    );
    expect({for (final r in journal.rows) (r.debit, r.credit, r.amount.minor)}, {('1200', '1590', 10000), ('1600', '1590', 3500)});
    expect(journal.rows.every((r) => (r.vat?.minor ?? 0) == 0), isTrue);
  });

  test('Sage: the money at the bank as a journal, the bill as a payment on money in transit', () {
    final trail = sageRowsOfPostings(
      tillMoneyPostings(currency: 'GBP'),
      book: (
        accounts: SageAccounts(reference: ActiveTaxReference.current),
        customers: const SageCustomers(memberNumbers: {}, sellerCountry: 'GB'),
        baseCurrency: 'GBP',
      ),
      parties: tillMoneyParties,
      documents: const {},
      kindText: (k) => postingKindLabel(_l, k),
      tillText: (p) => postingTillText(_l, p),
    );
    expect(trail.blockers, isEmpty);
    expect({for (final r in trail.rows) (r.type, r.nominal, r.netMinor)}, {
      ('JD', '1200', 10000),
      ('JC', '1590', 10000),
      ('PP', '1590', 3500),
    });
  });

  test('Sage 50 Canada and Business Central: every entry comes to nothing', () {
    final sage = buildSage50CaJournal(
      tillMoneyPostings(currency: 'CAD'),
      comment: (p) => postingText(_l, p),
      split: (posting, line, baseMinor) => const [],
    ) as Sage50CaFile;
    final amounts = [
      for (final r in sage.content.split('\r\n'))
        if (RegExp(r'^\d{4},').hasMatch(r)) _minor(r.split(',').last),
    ];
    expect((amounts.length, amounts.fold(0, (s, a) => s + a)), (4, 0));
    final bc = buildBcJournalXlsx(
      _postings,
      vatProductGroups: bcDefaultVatGroups(_postings),
      description: (p) => postingText(_l, p),
    ) as BcJournalFile;
    final rows = bc.table.skip(1).toList();
    expect((rows.length, rows.fold(0, (s, r) => s + ((r[7]! as XlsxAmount).value * 100).round())), (4, 0));
  });

  for (final profile in SafTFinancialProfile.values) {
    test('SAF-T ${profile.name}: both entries are a balanced file, or what stops it is named', () {
      switch (buildSafTFinancial(_safT(profile))) {
        case SafTFinancialRefused(:final gaps):
          expect(gaps, isNotEmpty);
          expect({for (final g in gaps) (g.kind, g.subject)}, _stops[profile]);
        case SafTFinancialFile(:final xml):
          expect(_stops[profile], isNull);
          int total(String tag) => [
            for (final m in RegExp('<(?:\\w+:)?$tag>([0-9.]+)<').allMatches(xml)) _minor(m.group(1)!),
          ].fold(0, (s, a) => s + a);
          expect((total('TotalDebit'), total('TotalCredit')), (13500, 13500));
      }
    });
  }
}

/// What stops a file, by profile; a profile that is not here makes one.
/// The Polish facts are typed by the person, and the list of Luxembourg that the
/// app carries has no account for money in transit; neither is about the till.
const _stops = {
  SafTFinancialProfile.luxembourg: {(SafTGapKind.standardAccount, '1590 Money in transit')},
  SafTFinancialProfile.poland: {(SafTGapKind.polishFact, '')},
};
