// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's credit note for the price alone names no quantity, and none of the files of the accountant needs one: 5.00
// before VAT at 5.5 % lowers the purchases by 5.00 and the deductible VAT by 0.28, the supplier is owed 5.28 less, and the
// entry balances in the FEC, the DATEV batch, the SAF-T and the journal CSV. The bill is that of
// 1570_credit_for_the_price.sql: five books at 13.00.
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accounting_journals.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo/features/money/domain/posting_rules_purchases.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import 'supplier_bill_vat_fixture.dart';
import 'support/datev_test_requests.dart';
import 'support/seeded_export_year.dart';

const _purchases = '4980';
const _vat = '1576';
const _suppliers = '1600';

final _book = PostingBook(
  accounts: [
    for (final (code, type) in const [
      (_suppliers, AccountType.liability),
      (_purchases, AccountType.expense),
      (_vat, AccountType.asset),
    ])
      BookAccount(
        id: 'acc-$code', workspaceId: 'ws', issuerSiteId: 'site', code: code, name: code, type: type, isPosting: true,
        origin: AccountOrigin.manual, revision: 1,
      ),
  ],
  mappings: [
    for (final (role, code) in const [
      (BookRole.suppliers, _suppliers),
      (BookRole.expenses, _purchases),
      (BookRole.vatInput, _vat),
    ])
      BookMapping(
        id: role.wire, workspaceId: 'ws', issuerSiteId: 'site', role: role, accountId: 'acc-$code',
        effectiveFrom: DateTime(2020), revision: 1,
      ),
  ],
  issuerSiteId: 'site',
);

/// A line of books: [quantity] of them, or an amount off their price where it is 0.
PurchaseLine _books(double quantity, int net, int vat) => PurchaseLine(
  lineNo: 1,
  description: 'Books',
  serviceId: 'book',
  unit: 'piece',
  quantity: quantity,
  grossCents: net + vat,
  netCents: net,
  taxCents: vat,
  taxRatePercent: 5.5,
  recoverableTaxCents: vat,
  recognitionKind: 'operating',
  priceOnly: quantity == 0,
);

/// What a file says of the note: cents by account, debits above zero.
const _expected = {_purchases: -500, _vat: -28, _suppliers: 528};

int _cents(String text) => text.isEmpty ? 0 : int.parse(text.replaceAll(RegExp('[,.]'), ''));

void main() {
  setUp(() => WorkspaceTime.install('Europe/Paris'));
  tearDown(WorkspaceTime.reset);

  final postings = purchasePostingsOf(
    purchases: [
      supplierBill('BILL', DateTime(2026, 3, 10), [_books(5, 6500, 358)]),
      supplierBill('NOTE', DateTime(2026, 3, 20), [_books(0, 500, 28)], kind: PurchaseKind.creditNote),
    ],
    book: _book,
    groupOf: (_) => 'reduced',
  );
  const acme = PostingParty(kind: 'supplier', number: '7', name: 'Acme');
  const parties = {'BILL': acme, 'NOTE': acme};

  test('the postings: purchases and VAT each by their own amount', () {
    final note = postings.singleWhere((p) => p.documentId == 'NOTE');
    expect(note.kind, PostingKind.supplierCreditNote);
    expect({for (final l in note.lines) l.accountCode: l.debit.minor - l.credit.minor}, _expected);
  });

  test('the FEC', () {
    final written = buildFecFromPostings(
      postings,
      accountNames: const {},
      parties: parties,
      journals: accountingJournalsOf(const {}),
    );
    expect(written.blockers, isEmpty);
    final rows = [for (final l in written.file.split('\r\n').skip(1)) l.split('\t')].where((r) => r.length == 18 && r[8] == 'NOTE');
    expect({for (final r in rows) r[4]: _cents(r[11]) - _cents(r[12])}, _expected);
  });

  test('the DATEV batch: both amounts against the Kreditor', () {
    final package = buildDatevPackage(
      DatevPackageRequest(
        request: datevTestRequest(),
        bookProfiles: const [],
        closed: (from, to) => false,
        memberSequence: NumberSequence.defaultsFor('member'),
        debtorBase: 10000,
        purchases: DatevPurchases(creditorBase: 70000, postings: postings, parties: parties),
      ),
    );
    expect(package.problems, isEmpty);
    final rows = datevTestParse(package.files['EXTF_Buchungsstapel_202603_purchases.csv']!).rows.where((r) => r[10] == 'NOTE');
    expect(rows.map((r) => (r[0], r[1], r[6], r[7])), [('5,00', 'S', '70007', _purchases), ('0,28', 'S', '70007', _vat)]);
  });

  test('the SAF-T', () {
    final doc = XmlDocument.parse(
      buildSafTFile(
        SafTRequest(
          invoices: const [],
          matches: const {},
          company: seededCompany,
          currency: 'EUR',
          softwareVersion: '1',
          createdAt: DateTime(2027, 1, 5),
          lineText: (l) => l.label,
          bookPostings: postings,
          reference: ActiveTaxReference.current,
        ),
      ),
    );
    int side(XmlElement line, String tag) => line.findAllElements(tag).fold(0, (s, e) => s + _cents(e.innerText));
    final note = doc.findAllElements('Transaction').singleWhere((t) => t.innerText.contains('NOTE'));
    expect({
      for (final l in note.childElements.expand((e) => [e, ...e.childElements]).where((e) => e.getElement('AccountID') != null))
        l.getElement('AccountID')!.innerText: side(l, 'DebitAmount') - side(l, 'CreditAmount'),
    }, _expected);
  });

  test('the journal CSV', () {
    final csv = buildGenericJournalCsv(
      AccountingInterchangeV1.fromPostings(
        book: const InterchangeBook(issuerSiteId: 'site', profileId: 'p', revision: 1, functionalCurrency: 'EUR'),
        period: FiscalYear(DateTime(2026), DateTime(2026, 12, 31)),
        postings: postings,
      ),
    );
    final rows = [for (final l in csv.split('\r\n')) l.replaceAll('"', '').split(',')].where((r) => r.length > 5 && r[5].startsWith('NOTE'));
    expect({for (final r in rows) r[2]: _cents(r[3]) - _cents(r[4])}, _expected);
  });
}
