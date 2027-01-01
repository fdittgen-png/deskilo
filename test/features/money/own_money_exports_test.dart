// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Own money put into the business and taken out of it, in every file that is
// written from the entries of the books: the bank and the own accounts hold it,
// each entry balances, and no account of income, cost or tax appears.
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
import 'support/own_money_postings.dart';

/// The words the files are written with here.
final _l = lookupAppLocalizations(const Locale('en'));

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

/// 5,000.00 in and 800.00 out: the bank holds 4,200.00 of it.
const _expected = {'1200': 420000, '1890': -500000, '1800': 80000};

/// The book of a business in [profile]'s country with these entries;
/// [standards] are the official accounts the person confirmed.
SafTFinancialRequest _safT(SafTFinancialProfile profile, Map<String, AccountMapValue> standards) {
  final seller = InvoiceParty(
    name: 'Salon', street: 'Hauptstrasse 5', city: 'Esch', postalCode: '4002',
    country: profile.country.isEmpty ? 'LU' : profile.country, legalId: 'B123456', vatId: 'LU12345678',
  );
  return SafTFinancialRequest(
    profile: profile,
    period: FiscalYear(DateTime(2026), DateTime(2026, 12, 31)),
    postings: ownMoneyPostings(),
    opening: const [],
    accountNames: ownMoneyAccounts,
    accountTypes: ownMoneyAccountTypes,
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
    confirmedStandards: standards,
  );
}

void main() {
  test('every entry is read, balanced, and named in words with its reference', () {
    expect(ownMoneyAnswer().unreadable, 0);
    final postings = ownMoneyPostings();
    expect(postings.every((p) => p.balanced), isTrue);
    expect([for (final p in postings) postingText(_l, p)], [
      'REF1 ${_l.acctKindOwnMoneyIn}',
      for (final n in ['REF2', 'REF3', 'REF3']) '$n ${_l.acctKindOwnMoneyOut}',
    ]);
  });

  test('DATEV: the bank and the own accounts hold it, among the movements of the bank', () {
    final package = buildDatevPackage(
      DatevPackageRequest(
        request: datevTestRequest(),
        bookProfiles: const [],
        closed: (from, to) => false,
        memberSequence: NumberSequence.defaultsFor('member'),
        debtorBase: 10000,
        purchases: DatevPurchases(creditorBase: 70000, postings: ownMoneyPostings()),
      ),
    );
    expect(package.problems, isEmpty);
    final rows = [
      for (final MapEntry(:key, :value) in package.files.entries)
        if (key.startsWith('EXTF_Buchungsstapel_'))
          for (final r in datevTestParse(value).rows)
            if (r.any((f) => f.contains('Privateinlage') || f.contains('Privatentnahme'))) (key, r),
    ];
    expect(_held([
      for (final (_, r) in rows)
        for (final (account, sign) in [(r[6], 1), (r[7], -1)])
          (account, _minor(r[0]) * sign * (r[1].contains('S') ? 1 : -1)),
    ]), _expected);
    expect({for (final (file, _) in rows) file}.single, contains('bank'));
  });

  test('FEC: each account with its amount and its name', () {
    final fec = buildFecFromPostings(
      ownMoneyPostings(),
      accountNames: ownMoneyAccounts,
      partyRule: accountingTargets.firstWhere((t) => t.id == 'fec').customerIdRule,
      journals: accountingJournalsOf(const {}),
    );
    expect(fec.blockers, isEmpty);
    final rows = [for (final r in fec.file.split(RegExp(r'\r?\n')).skip(1)) if (r.isNotEmpty) r.split('\t')];
    expect(_held([for (final r in rows) (r[4], _minor(r[11]) - _minor(r[12]))]), _expected);
    expect({for (final r in rows) (r[4], r[5])}, {for (final e in ownMoneyAccounts.entries) (e.key, e.value)});
    expect({for (final r in rows) r[10]}, {
      "Apport de l'exploitant ou d'un associé REF1",
      "Prélèvement de l'exploitant ou d'un associé REF2",
      "Prélèvement de l'exploitant ou d'un associé REF3",
    });
  });

  test('CSV journal: each account with its amount', () {
    final csv = buildGenericJournalCsv(
      AccountingInterchangeV1.fromPostings(
        book: const InterchangeBook(issuerSiteId: 's', profileId: 'p', revision: 1, functionalCurrency: 'EUR'),
        period: FiscalYear(DateTime(2026), DateTime(2026, 12, 31)),
        postings: ownMoneyPostings(),
      ),
    );
    final [head, ...rows] = [
      for (final r in csv.split('\r\n'))
        if (r.isNotEmpty) r.replaceAll('"', '').split(','),
    ];
    final (d, c) = (head.indexOf('Debit'), head.indexOf('Credit'));
    int account(List<String> row) => row.indexWhere(ownMoneyAccounts.containsKey);
    expect(_held([for (final r in rows) (r[account(r)], _minor(r[d]) - _minor(r[c]))]), _expected);
  });

  test('Swiss journal: one row for each entry, without a tax', () {
    final journal = swissJournalOf(
      ownMoneyPostings(),
      reference: ActiveTaxReference.current,
      kindText: (k) => postingKindLabel(_l, k),
      tillText: (p) => postingTillText(_l, p),
    );
    expect(journal.missingCodes, isEmpty);
    expect([for (final r in journal.rows) (r.debit, r.credit, r.amount.minor, r.vatCode, r.ziffer)], [
      ('1200', '1890', 500000, '', ''), ('1800', '1200', 80000, '', ''), ('1800', '1200', 12000, '', ''), ('1200', '1800', 12000, '', ''),
    ]);
  });

  test('Sage 50, Sage 50 Canada and the sheet of Business Central: nothing is missing and nothing is doubled', () {
    final trail = sageRowsOfPostings(
      ownMoneyPostings(currency: 'GBP'),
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
    expect({for (final r in trail.rows) r.taxCode}, {'T9'}, reason: 'own money is outside VAT');
    final canada = buildSage50CaJournal(
      ownMoneyPostings(currency: 'CAD'),
      comment: (p) => postingText(_l, p),
      split: (posting, line, baseMinor) => const [],
    ) as Sage50CaFile;
    expect(_held([
      for (final r in canada.content.split('\r\n'))
        if (RegExp(r'^\d{4},').hasMatch(r)) (r.split(',').first, _minor(r.split(',').last)),
    ]), _expected);
    final sheet = buildBcJournalXlsx(
      ownMoneyPostings(),
      vatProductGroups: bcDefaultVatGroups(ownMoneyPostings()),
      description: (p) => postingText(_l, p),
    ) as BcJournalFile;
    expect(_held([
      for (final r in sheet.table.skip(1))
        (r.map((v) => '$v').firstWhere(ownMoneyAccounts.containsKey), ((r[7]! as XlsxAmount).value * 100).round()),
    ]), _expected);
  });

  for (final profile in SafTFinancialProfile.values) {
    test('SAF-T ${profile.name}: a balanced file with every entry once, or what stops it is named', () {
      switch (buildSafTFinancial(_safT(profile, _confirmed[profile] ?? const {}))) {
        case SafTFinancialRefused(:final gaps):
          expect({for (final g in gaps) (g.kind, g.subject)}, _stops[profile]);
        case SafTFinancialFile(:final xml):
          expect(_stops[profile], isNull);
          int total(String tag) => [
            for (final m in RegExp('<(?:\\w+:)?$tag>([0-9.]+)<').allMatches(xml)) _minor(m.group(1)!),
          ].fold(0, (s, a) => s + a);
          expect((total('TotalDebit'), total('TotalCredit')), (604000, 604000));
          for (final MapEntry(key: code, value: name) in ownMoneyAccounts.entries) {
            expect(xml, allOf(contains(code), contains(name)));
          }
      }
    });
  }
}

/// The official accounts the person chooses at the export of Austria: the list
/// suggests none for own money, for it depends on the legal form.
const _confirmed = {
  SafTFinancialProfile.austria: {
    '1200': AccountMapValue(format: 'saf_t', role: 'bank', account: '2800', label: 'Guthaben bei Kreditinstituten'),
    '1890': AccountMapValue(format: 'saf_t', role: 'own_money:in', account: '9600', label: 'Privat'),
    '1800': AccountMapValue(format: 'saf_t', role: 'own_money:out', account: '9600', label: 'Privat'),
  },
};

const _ownAccounts = {
  (SafTGapKind.standardAccount, '1890 Privateinlagen'),
  (SafTGapKind.standardAccount, '1800 Privatentnahmen'),
};

/// What stops a file, by profile; a profile that is not here makes one. The
/// lists of these countries have no account for own money yet: a person adds it.
const _stops = {
  SafTFinancialProfile.norway: _ownAccounts,
  SafTFinancialProfile.luxembourg: _ownAccounts,
  SafTFinancialProfile.romania: _ownAccounts,
  SafTFinancialProfile.poland: {(SafTGapKind.polishFact, '')},
};
