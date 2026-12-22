// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods and services in the books: the same documents, to the cent, as the
// server's own test (supabase/tests/database/869_goods_in_the_books.sql).
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo/features/money/domain/posting_rules_purchases.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

const _codes = {
  BookRole.customers: '411',
  BookRole.revenue: '706',
  BookRole.revenueGoods: '707',
  BookRole.vatOutput: '44571',
  BookRole.vatInput: '44566',
  BookRole.vatPending: '44574',
  BookRole.suppliers: '401',
  BookRole.expenses: '606',
  BookRole.purchasesGoods: '607',
  BookRole.stock: '370',
};

/// The chart of [_codes] without [unmapped]; the goods kinds book from [goodsFrom].
PostingBook _book({Set<BookRole> unmapped = const {}, DateTime? goodsFrom, bool goodsPosting = true}) => PostingBook(
  issuerSiteId: 'site',
  accounts: [
    for (final MapEntry(key: role, value: code) in _codes.entries)
      BookAccount(
        id: code,
        workspaceId: 'ws',
        issuerSiteId: 'site',
        code: code,
        name: code,
        type: role.type,
        isPosting: goodsPosting || (role != BookRole.revenueGoods && role != BookRole.purchasesGoods),
        origin: AccountOrigin.manual,
        revision: 1,
      ),
  ],
  mappings: [
    for (final MapEntry(key: role, value: code) in _codes.entries)
      if (!unmapped.contains(role))
        BookMapping(
          id: role.wire,
          workspaceId: 'ws',
          issuerSiteId: 'site',
          role: role,
          accountId: code,
          effectiveFrom: role == BookRole.revenueGoods || role == BookRole.purchasesGoods
              ? goodsFrom ?? DateTime(2026)
              : DateTime(2026),
          revision: 1,
        ),
  ],
);

final _one = parseCommercialDecimal('1').value!;

const _goodsKinds = {BookRole.revenueGoods, BookRole.purchasesGoods};

InvoiceLine _line(CommercialSupply supply, int net, int tax, double percent) => InvoiceLine(
  label: supply.wire,
  amountCents: net + tax,
  vatPercent: percent,
  vatCategory: percent == 0 ? '' : 'S',
  commercial: CommercialLineV1(
    lineId: '${supply.wire}-$net-$percent',
    quantity: _one,
    unit: const CommercialUnit(code: 'piece', unEceCode: 'C62', label: 'piece'),
    unitPrice: CommercialUnitPrice(
      amount: _one,
      currency: 'EUR',
      gross: true,
      baseQuantity: _one,
    ),
    supply: supply,
    amounts: CommercialAmounts(
      currency: 'EUR',
      netMinor: net,
      taxMinor: tax,
      grossMinor: net + tax,
      rule: 'half_up_per_line',
    ),
  ),
);

InvoiceVatTotal _total(double percent, int net, int tax) =>
    InvoiceVatTotal(percent: percent, category: 'S', grossCents: net + tax, netCents: net, vatCents: tax);

Invoice _invoice(String number, List<InvoiceLine> lines, List<InvoiceVatTotal> totals, {DateTime? on}) => Invoice(
  id: number,
  workspaceId: 'ws',
  number: number,
  title: 'T',
  currency: 'EUR',
  totalCents: lines.fold(0, (s, l) => s + l.amountCents),
  lines: lines,
  vatTotals: totals,
  issuedAt: on ?? DateTime(2026, 3, 5),
  memberId: 'm',
  issuerMemberId: 'm',
  memberName: 'Ana',
  memberAddress: '',
  workspaceName: 'w',
  workspaceAddress: '',
  issuerName: 'Flo',
  signature: '',
);

/// A service and goods at the standard rate, goods alone at the reduced one.
Invoice _mixed({DateTime? on}) => _invoice('GS-1', [
  _line(CommercialSupply.general, 10000, 2000, 20),
  _line(CommercialSupply.goods, 5000, 1000, 20),
  _line(CommercialSupply.goods, 2000, 110, 5.5),
], [
  _total(20, 15000, 3000),
  _total(5.5, 2000, 110),
], on: on);

String _group(InvoiceVatTotal t) => t.percent >= 20 ? 'standard' : 'reduced';

PostingSet _post(Invoice i, PostingBook book, {VatTaxPointIndex? taxPoints}) =>
    postingsOf(invoices: [i], matches: const {}, book: book, groupOf: _group, taxPoints: taxPoints);

List<String> _lines(Posting p) => [
  for (final l in p.lines)
    '${l.accountCode}:${l.debit.minor != 0 ? 'D${l.debit.minor}' : 'C${l.credit.minor}'}',
];

List<Posting> _bill(PurchasePurpose purpose, PostingBook book) => purchasePostingsOf(
  purchases: [
    PurchaseDetail(
      summary: PurchaseSummary(
        id: 'B-1',
        kind: PurchaseKind.memberReceipt,
        state: PurchaseState.approved,
        category: 'supplies',
        reference: 'B-1',
        currency: 'EUR',
        originalDate: DateTime(2026, 3, 10),
      ),
      revision: 1,
      lines: [
        PurchaseLine(
          lineNo: 1,
          description: 'mugs',
          grossCents: 3600,
          netCents: 3000,
          taxCents: 600,
          taxRatePercent: 20,
          recoverableTaxCents: 600,
          recognitionKind: purpose.wire,
        ),
      ],
      sources: const [],
      obligations: const [],
    ),
  ],
  book: book,
  groupOf: (_) => 'standard',
);

void main() {
  test('goods book to their own account, each tax line right after its base', () {
    final set = _post(_mixed(), _book());
    expect(set.blockers, isEmpty);
    expect(_lines(set.postings.single), [
      '411:D20110', '706:C10000', '44571:C2000', '707:C5000', '44571:C1000', '707:C2000', '44571:C110', //
    ]);
    expect(set.postings.single.balanced, isTrue);
  });

  test('a book without the kind keeps the journal it had, whatever the supply', () {
    final set = _post(_mixed(), _book(unmapped: _goodsKinds));
    expect(set.blockers, isEmpty);
    const before = ['411:D20110', '706:C15000', '44571:C3000', '706:C2000', '44571:C110'];
    expect(_lines(set.postings.single), before);
    // a kind that books from a later day changes no earlier document
    expect(_lines(_post(_mixed(), _book(goodsFrom: DateTime(2026, 7))).postings.single), before);
    expect(_lines(_post(_mixed(on: DateTime(2026, 7, 2)), _book(goodsFrom: DateTime(2026, 7))).postings.single),
        contains('707:C5000'));
  });

  test('an account that takes no posting never blocks a sale or a purchase of goods', () {
    final book = _book(goodsPosting: false);
    expect(_lines(_post(_mixed(), book).postings.single), contains('706:C15000'));
    expect(_lines(_bill(PurchasePurpose.stock, book).single), contains('370:D3000'));
    expect(book.blockers, isEmpty);
  });

  test('a business that sells goods alone needs no account for services', () {
    final goods = _invoice('GS-2', [_line(CommercialSupply.goods, 5000, 1000, 20)], [_total(20, 5000, 1000)]);
    final set = _post(goods, _book(unmapped: {BookRole.revenue}));
    expect(set.blockers, isEmpty);
    expect(_lines(set.postings.single), ['411:D6000', '707:C5000', '44571:C1000']);
  });

  test('a credit note mirrors the sale, and an untaxed document books the goods it sold', () {
    final credit = _invoice('CN-2', [_line(CommercialSupply.goods, -5000, -1000, 20)], [_total(20, -5000, -1000)]);
    expect(_lines(_post(credit, _book()).postings.single), ['411:C6000', '707:D5000', '44571:D1000']);
    final untaxed = _invoice('GS-3', [
      _line(CommercialSupply.general, 700, 0, 0),
      _line(CommercialSupply.goods, 300, 0, 0),
    ], const []);
    expect(_lines(_post(untaxed, _book()).postings.single), ['411:D1000', '706:C700', '707:C300']);
  });

  test('goods bought for resale are a purchase of goods; a running cost stays one', () {
    expect(_lines(_bill(PurchasePurpose.stock, _book()).single), ['607:D3000', '44566:D600', '411:C3600']);
    expect(_lines(_bill(PurchasePurpose.operating, _book()).single), ['606:D3000', '44566:D600', '411:C3600']);
    expect(_lines(_bill(PurchasePurpose.stock, _book(unmapped: _goodsKinds)).single),
        ['370:D3000', '44566:D600', '411:C3600']);
  });

  test('without either kind a purchase for resale waits for stock, as before', () {
    final book = _book(unmapped: {..._goodsKinds, BookRole.stock});
    _bill(PurchasePurpose.stock, book);
    expect(book.blockers.single.subject, 'stock');
  });

  test('an export that states the base of a tax line states its own base', () {
    final posting = _post(_mixed(), _book()).postings.single;
    final bases = <int>[];
    buildSage50CaJournal([posting], comment: (_) => 'c', split: (p, line, base) {
      bases.add(base);
      return const [];
    });
    expect(bases, [10000, 5000, 2000]);
  });

  test('neither kind is required of a book', () {
    expect(_goodsKinds.where(bookRoleRequired), isEmpty);
  });

  test('the French suggested chart keeps goods apart, the others have one account', () {
    List<(String, BookRole)> goodsOf(String country) => [
      for (final s in suggestedAccounts(
        workspaceId: 'ws',
        issuerSiteId: 'site',
        countryCode: country,
        regime: VatRegime.notSubject,
      ))
        if (_goodsKinds.contains(s.role)) (s.account.code, s.role),
    ];
    expect(goodsOf('FR'), [('707000', BookRole.revenueGoods), ('607000', BookRole.purchasesGoods)]);
    for (final other in ['DE', 'ES', 'IT', 'GB', 'CH', 'US']) {
      expect(goodsOf(other), isEmpty, reason: other);
    }
  });
}
