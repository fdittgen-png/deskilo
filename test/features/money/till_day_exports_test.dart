// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A closed day at the till, a correction and the money given back in every file
// that is written from the entries of the books: whole, balanced, and with the
// receipts the day sums up. The accounts are the test's own.
import 'dart:convert';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/generic_journal_export.dart';
import 'package:deskilo/features/money/domain/accounting_format.dart';
import 'package:deskilo/features/money/domain/accounting_journals.dart';
import 'package:deskilo/features/money/domain/bc_journal_xlsx.dart';
import 'package:deskilo/features/money/presentation/accounting_export_refusals.dart';
import 'package:deskilo/features/money/presentation/posting_kind_labels.dart';
import 'package:deskilo/features/money/presentation/saft_gap_text.dart';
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

/// The till's entries and their one customer.
final _postings = tillPostings();
final _parties = withTillCustomers(_postings, const {});

/// The debits and the credits of the three entries: 131.70 and twice 11.90.
const _total = 13170 + 1190 + 1190;

/// The minor units of [text], written with a point or a comma; an empty cell
/// is nothing.
int _minor(String text) => text.isEmpty ? 0 : (double.parse(text.replaceAll(',', '.')) * 100).round();

/// The sum of [texts] in minor units.
int _sum(Iterable<String> texts) => texts.fold(0, (s, t) => s + _minor(t));

/// The till's day as a business sells it that has one rate of tax, as in Denmark.
List<Posting> _atOneRate() => PostingSet.fromJson(
  jsonDecode(
        jsonEncode({
          'postings': [tillDayJson(), ...tillCorrectionJson()],
          'blockers': const <Object?>[],
        }).replaceAll('"reduced"', '"standard"'),
      )
      as Map<String, Object?>,
).postings;

/// The till's book in [profile], sold by a business of its country, with what the person types into the header.
SafTFinancialRequest _safT(SafTFinancialProfile profile) {
  final seller = InvoiceParty(
    name: 'Salon', street: 'Hauptstrasse 5', city: 'Esch', postalCode: '4002',
    country: profile.country.isEmpty ? 'LU' : profile.country, legalId: 'B123456', vatId: 'LU12345678',
  );
  SafTFinancialRequest request(Map<String, AccountMapValue> confirmed) => SafTFinancialRequest(
    profile: profile,
    period: FiscalYear(DateTime(2026), DateTime(2026, 12, 31)),
    postings: profile == SafTFinancialProfile.denmark ? _atOneRate() : _postings,
    opening: const [],
    accountNames: tillAccounts,
    accountTypes: tillAccountTypes,
    parties: _parties,
    partyDetails: safTPartyDetails(parties: _parties, invoices: const [], suppliers: const [], seller: seller),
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
  // In Austria the person confirms the account of each; here every suggestion is taken as it is.
  return request({
    for (final s in safTStandardSuggestions(request(const {})))
      s.code: ?s.suggestion,
  });
}

void main() {
  test('FEC: balanced, the tickets in the text, the till as one customer', () {
    final fec = buildFecFromPostings(
      _postings,
      accountNames: tillAccounts,
      parties: _parties,
      partyRule: accountingTargets.firstWhere((t) => t.id == 'fec').customerIdRule,
      journals: accountingJournalsOf(const {}),
    );
    expect(fec.blockers, isEmpty);
    final rows = [for (final r in fec.file.split(RegExp(r'\r?\n')).skip(1)) if (r.isNotEmpty) r.split('\t')];
    expect((_sum(rows.map((r) => r[11])), _sum(rows.map((r) => r[12]))), (_total, _total));
    expect(rows.first[10], 'Journée de caisse Z-2026-1, tickets T-1 à T-7 (7)');
    expect(rows.firstWhere((r) => r[10].startsWith('Correction'))[10], endsWith('vendu le 30.11.2026'));
    expect({for (final r in rows) if (r[4] == '1400') (r[6], r[7])}, {('140TILL', 'Clients de la caisse')});
    expect({for (final r in rows) r[2]}.length, 3, reason: 'each entry has its own number');
  });

  test('CSV journal: balanced', () {
    final csv = buildGenericJournalCsv(
      AccountingInterchangeV1.fromPostings(
        book: const InterchangeBook(issuerSiteId: 's', profileId: 'p', revision: 1, functionalCurrency: 'EUR'),
        period: FiscalYear(DateTime(2026), DateTime(2026, 12, 31)),
        postings: _postings,
        parties: _parties,
      ),
    );
    final [head, ...rows] = [
      for (final r in csv.split('\r\n'))
        if (r.isNotEmpty) r.replaceAll('"', '').split(','),
    ];
    final (d, c) = (head.indexOf('Debit'), head.indexOf('Credit'));
    expect((d, c), (3, 4), reason: '$head');
    expect((_sum(rows.map((r) => r[d])), _sum(rows.map((r) => r[c]))), (_total, _total));
  });

  test('Swiss journal: as much debit as credit, the tax with its revenue', () {
    final journal = swissJournalOf(
      _postings.take(1).toList(),
      reference: ActiveTaxReference.current,
      kindText: (k) => postingKindLabel(_l, k),
      tillText: (p) => postingTillText(_l, p),
      parties: _parties,
    );
    // Several debits against several credits: each row names its own account and leaves the other one empty.
    int on(String Function(SwissJournalRow r) account) =>
        journal.rows.where((r) => account(r).isNotEmpty).fold(0, (s, r) => s + r.amount.minor);
    expect((on((r) => r.debit), on((r) => r.credit)), (13170, 13170));
    expect(journal.rows.fold(0, (s, r) => s + (r.vat?.minor ?? 0)), 1970);
    expect(journal.rows.first.text, 'Z-2026-1 Day at the till, 7 receipts, T-1 to T-7');
  });

  /// Sage's audit trail of [postings], which stand in pounds.
  SageAuditTrail sage(List<Posting> postings) => sageRowsOfPostings(
    postings,
    book: (
      accounts: SageAccounts(reference: ActiveTaxReference.current),
      customers: const SageCustomers(memberNumbers: {}, sellerCountry: 'GB'),
      baseCurrency: 'GBP',
    ),
    parties: const {'invoice-1': PostingParty(kind: 'member', number: 'M1', name: 'Ann')},
    documents: const {},
    kindText: (k) => postingKindLabel(_l, k),
    tillText: (p) => postingTillText(_l, p),
  );

  test('Sage: the day as journal lines, as much debit as credit', () {
    final trail = sage(tillPostings(currency: 'GBP'));
    expect(trail.blockers, isEmpty);
    int of(String type) => trail.rows.where((r) => r.type == type).fold(0, (s, r) => s + r.netMinor);
    expect((of('JD'), of('JC')), (_total, _total));
    expect(trail.rows.first.details, startsWith('Z-2026-1 Day at the till, 7 receipts, T-1'));
  });

  test('Sage: an invoice paid at the till in two ways keeps both, on their accounts', () {
    final receipt = PostingSet.fromJson({
      'postings': [
        {
          'journal': 'bank', 'date': '2026-12-12', 'kind': 'receipt', 'document_id': 'invoice-1',
          'document_number': 'F-1', 'currency': 'GBP',
          'lines': [
            tillLine('cash', '1000', 3000),
            tillLine('card_receipts', '1360', 2000),
            tillLine('customers', '1400', -5000),
          ],
        },
      ],
      'blockers': const <Object?>[],
    }).postings;
    final trail = sage(receipt);
    expect([for (final r in trail.rows) (r.type, r.nominal, r.netMinor)], [('SR', '1000', 3000), ('SR', '1360', 2000)]);
  });

  test('Sage 50 Canada: every entry comes to nothing', () {
    final file = buildSage50CaJournal(
      tillPostings(currency: 'CAD'),
      comment: (p) => postingText(_l, p),
      split: (posting, line, baseMinor) => const [],
    ) as Sage50CaFile;
    final amounts = [
      for (final r in file.content.split('\r\n'))
        if (RegExp(r'^\d{4},').hasMatch(r)) r.split(',').last,
    ];
    expect(amounts.length, 13);
    expect(_sum(amounts), 0);
  });

  test('Business Central: the amounts come to nothing', () {
    final file = buildBcJournalXlsx(
      _postings,
      vatProductGroups: bcDefaultVatGroups(_postings),
      description: (p) => postingText(_l, p),
    ) as BcJournalFile;
    final rows = file.table.skip(1).toList();
    expect(rows.length, 13);
    expect(rows.fold(0, (s, r) => s + ((r[7]! as XlsxAmount).value * 100).round()), 0);
    expect(rows.first[6], contains('7 receipts, T-1 to T-7'));
  });

  // The accounts of the till the official list of a country has none for, as the app carries that list. No file is made
  // without them. Denmark and Poland ask for no such account.
  const withoutPlace = {SafTFinancialProfile.luxembourg: ['1360 Card receipts', '4900 Cash differences']};
  for (final profile in SafTFinancialProfile.values) {
    test('SAF-T ${profile.name}: the day of the till is a balanced file, or what stops it is named', () {
      final result = buildSafTFinancial(_safT(profile));
      if (profile == SafTFinancialProfile.poland) {
        // The Polish facts are typed by the person; none of them is about the till.
        expect({for (final g in (result as SafTFinancialRefused).gaps) g.kind}, {SafTGapKind.polishFact});
        return;
      }
      if (withoutPlace[profile] case final accounts?) {
        expect(
          [for (final g in (result as SafTFinancialRefused).gaps) (g.kind, g.subject)],
          [for (final a in accounts) (SafTGapKind.standardAccount, a)],
        );
        return;
      }
      if (result is SafTFinancialRefused) fail([for (final g in result.gaps) '${g.kind.name} ${g.subject}'].join('; '));
      final xml = (result as SafTFinancialFile).xml;
      int total(String tag) => _sum([for (final m in RegExp('<(?:\\w+:)?$tag>([0-9.]+)<').allMatches(xml)) m.group(1)!]);
      expect(total('TotalDebit'), _total);
      expect(total('TotalCredit'), _total);
      // Romania names a customer without a VAT number by its number alone.
      expect(xml, contains(profile.romaniaShape ? '>TILL<' : 'Till customers'));
    });
  }

  // Each account of the till under the number of the country's own list; the source of each is named beside its row.
  for (final (profile, cash, cards, difference) in [
    (SafTFinancialProfile.austria, '2700', '2885', '7840'),
    (SafTFinancialProfile.luxembourg, '516', null, null),
    (SafTFinancialProfile.norway, '1900', '1570', '7700'),
    (SafTFinancialProfile.romania, '5311', '5125', '6588'),
  ]) {
    test('SAF-T ${profile.name}: cash, card receipts and cash difference in the official list', () {
      final found = {for (final s in safTStandardSuggestions(_safT(profile))) s.code: s.suggestion?.account};
      expect((found['1000'], found['1360'], found['4900']), (cash, cards, difference));
    });
  }

  for (final locale in AppLocalizations.supportedLocales) {
    test('the refusal in ${locale.languageCode} names the account without a place, and once what to do', () {
      final l10n = lookupAppLocalizations(locale);
      const gaps = [
        SafTGap(SafTGapKind.standardAccount, '1360 Card receipts'),
        SafTGap(SafTGapKind.standardAccount, '4900 Cash differences'),
      ];
      final text = safTRefusalText(l10n, gaps, standardsAsked: false);
      expect(text, allOf(contains('1360 Card receipts'), contains('4900 Cash differences'), contains('SAF-T')));
      expect(l10n.saftStandardAccountAdvice, contains(l10n.invoiceExportGenericJournal), reason: 'the export by its name');
      expect(l10n.saftStandardAccountAdvice.allMatches(text), hasLength(1));
      expect(safTRefusalText(l10n, gaps, standardsAsked: true), isNot(contains(l10n.saftStandardAccountAdvice)));
    });
  }

  group('DATEV', () {
    /// The export of the year with [purchases].
    DatevPackage package(DatevPurchases? purchases) => buildDatevPackage(
      DatevPackageRequest(
        request: datevTestRequest(),
        bookProfiles: const [],
        closed: (from, to) => false,
        memberSequence: NumberSequence.defaultsFor('member'),
        debtorBase: 10000,
        purchases: purchases,
      ),
    );

    /// The rows of [p] whose text names the till.
    List<List<String>> tillRows(DatevPackage p) => [
      for (final MapEntry(:key, :value) in p.files.entries)
        if (key.startsWith('EXTF_Buchungsstapel_'))
          for (final row in datevTestParse(value).rows)
            if (row.any((f) => f.contains('Kassen'))) row,
    ];

    test('the day goes gross to the accounts of its rates, the rest to the till customers', () {
      final done = package(DatevPurchases(creditorBase: 70000, postings: _postings, parties: _parties));
      expect(done.problems, isEmpty);
      final on = <String, int>{};
      for (final r in tillRows(done)) {
        final (cents, account, against) = (_minor(r[0]), r[6], r[7]);
        final debit = r[1].contains('S');
        for (final (code, amount) in [(account, debit ? cents : -cents), (against, debit ? -cents : cents)]) {
          on[code] = (on[code] ?? 0) + amount;
        }
      }
      expect(on.values.fold(0, (s, v) => s + v), 0);
      expect(on, {'1000': 8800, '1360': 3970 - 1190, '8400': -11900 + 1190, '8300': -1070, '4900': 200, '10000': 0});
      expect(done.files[datevStammdatenFileName], contains('Kassenkunden'));
    });

    test('without the till the export is the same to the byte', () {
      final before = package(const DatevPurchases(creditorBase: 70000));
      expect(package(null).files, before.files);
      expect(tillRows(before), isEmpty);
      expect(before.files[datevStammdatenFileName], isNot(contains('Kassenkunden')));
    });
  });

  testWidgets('without an account for the cash no file is written, and the refusal names it', (tester) async {
    late FormatRefusal refusal;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            refusal = journalRefusalOf(context, const JournalBlocked(['cash']))!;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(refusal.why, contains('Kasse'));
    expect(refusal.fix, ExportFix.bookAccounts);
  });
}
