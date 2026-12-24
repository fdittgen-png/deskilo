// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2365 — the purchase side of the posting rules, worked by hand: a supplier
// bill of 180.00 (120.00 at 20 % fully recoverable, 60.00 at 20 % with 5.00
// of its 10.00 tax recoverable), paid 180.00 on 2 April; a supplier credit
// note of 30.00; a member's receipt of 12.00 credited to the member's
// account and reimbursed on 20 March (0524); a draft bill (nothing until
// approved).
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo/features/money/domain/posting_rules_purchases.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'supplier_bill_vat_fixture.dart';

BookAccount _account(String code, AccountType type) => BookAccount(
  id: 'acc-$code',
  workspaceId: 'ws',
  issuerSiteId: 'site',
  code: code,
  name: code,
  type: type,
  isPosting: true,
  origin: AccountOrigin.manual,
  revision: 1,
);

BookMapping _map(BookRole role, String code) => BookMapping(
  id: role.wire,
  workspaceId: 'ws',
  issuerSiteId: 'site',
  role: role,
  accountId: 'acc-$code',
  effectiveFrom: DateTime(2020),
  revision: 1,
);

PostingBook _book({bool suppliers = true}) => PostingBook(
  accounts: [
    _account('401', AccountType.liability),
    _account('411', AccountType.asset),
    _account('512', AccountType.asset),
    _account('606', AccountType.expense),
    _account('44566', AccountType.asset),
    _account('44586', AccountType.liability),
  ],
  mappings: [
    if (suppliers) _map(BookRole.suppliers, '401'),
    _map(BookRole.customers, '411'),
    _map(BookRole.bank, '512'),
    _map(BookRole.expenses, '606'),
    _map(BookRole.vatInput, '44566'),
    _map(BookRole.vatPending, '44586'),
  ],
  issuerSiteId: 'site',
);

PurchaseDetail _doc(
  String id,
  PurchaseKind kind,
  List<PurchaseLine> lines, {
  PurchaseState state = PurchaseState.approved,
  CreditorKind creditor = CreditorKind.supplier,
  List<SettlementAllocation> paid = const [],
}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: id,
    kind: kind,
    state: state,
    category: 'supplies',
    reference: id,
    currency: 'EUR',
    originalDate: DateTime(2026, 3, 10),
  ),
  revision: 1,
  lines: lines,
  sources: const [],
  obligations: [
    PurchaseObligation(
      id: 'o-$id',
      purchaseId: id,
      creditorKind: creditor,
      creditorId: 'c',
      amountCents: 0,
      currency: 'EUR',
      appliedCents: 0,
      remainingCents: 0,
      allocations: paid,
    ),
  ],
);

PurchaseLine _l(int no, int net, int tax, int recoverable) => PurchaseLine(
  lineNo: no,
  description: 'line $no',
  grossCents: net + tax,
  netCents: net,
  taxCents: tax,
  taxRatePercent: 20,
  recoverableTaxCents: recoverable,
);

List<String> _lines(Posting p) => [
  for (final l in p.lines)
    '${l.accountCode}:${l.debit.minor != 0 ? 'D${l.debit.minor}' : 'C${l.credit.minor}'}',
];

void main() {
  final postings = purchasePostingsOf(
    purchases: [
      _doc(
        'B-1',
        PurchaseKind.bill,
        [_l(1, 10000, 2000, 2000), _l(2, 5000, 1000, 500)],
        paid: [
          SettlementAllocation(
            id: 'pay',
            isReversal: false,
            amountCents: 18000,
            method: 'transfer',
            reference: 'SEPA',
            paidOn: DateTime(2026, 4, 2),
          ),
          const SettlementAllocation(
            id: 'credit',
            isReversal: false,
            isCredit: true,
            amountCents: 3000,
            method: '',
            reference: '',
          ),
        ],
      ),
      _doc('CN-S1', PurchaseKind.creditNote, [_l(1, 2500, 500, 500)]),
      _doc(
        'R-M1',
        PurchaseKind.memberReceipt,
        [_l(1, 1000, 200, 200)],
        creditor: CreditorKind.member,
        paid: [
          SettlementAllocation(
            id: 'back',
            isReversal: false,
            amountCents: 1200,
            method: 'transfer',
            reference: 'refund',
            paidOn: DateTime(2026, 3, 20),
          ),
        ],
      ),
      _doc('B-DRAFT', PurchaseKind.bill, [
        _l(1, 100, 20, 20),
      ], state: PurchaseState.draft),
    ],
    book: _book(),
    groupOf: (p) => p >= 20 ? 'standard' : 'reduced',
  );

  Posting only(String number, PostingKind kind) =>
      postings.singleWhere((p) => p.documentNumber == number && p.kind == kind);

  test('only the approved documents and the money paid post', () {
    expect(postings.map((p) => (p.documentNumber, p.kind)), [
      ('B-1', PostingKind.supplierBill),
      ('B-1', PostingKind.supplierPayment),
      ('CN-S1', PostingKind.supplierCreditNote),
      ('R-M1', PostingKind.memberReceipt),
      ('R-M1', PostingKind.reimbursement),
    ]);
    expect(postings.every((p) => p.balanced), isTrue);
  });

  test('the bill: the cost with what cannot be recovered, the recoverable tax apart', () {
    final bill = postings.first;
    expect(bill.journal, PostingJournal.purchases);
    expect(bill.date, DateTime(2026, 3, 10));
    expect(_lines(bill), [
      '606:D10000',
      '44566:D2000',
      '606:D5500',
      '44566:D500',
      '401:C18000',
    ]);
    expect(bill.lines[1].qualifier, 'standard');
  });

  test('the payment is money out on the day it was paid; a credit is not', () {
    final pay = postings[1];
    expect(pay.journal, PostingJournal.bank);
    expect(pay.date, DateTime(2026, 4, 2));
    expect(_lines(pay), ['401:D18000', '512:C18000']);
  });

  test('a supplier credit note mirrors a bill', () {
    expect(_lines(only('CN-S1', PostingKind.supplierCreditNote)), [
      '606:C2500',
      '44566:C500',
      '401:D3000',
    ]);
  });

  test('a member receipt credits the member\'s account, and the money '
      'paid back debits it (0524)', () {
    expect(_lines(only('R-M1', PostingKind.memberReceipt)), [
      '606:D1000',
      '44566:D200',
      '411:C1200',
    ]);
    final back = only('R-M1', PostingKind.reimbursement);
    expect(
      (back.journal, back.date),
      (PostingJournal.bank, DateTime(2026, 3, 20)),
    );
    expect(_lines(back), ['411:D1200', '512:C1200']);
  });

  test('a missing suppliers mapping blocks with its name', () {
    final book = _book(suppliers: false);
    purchasePostingsOf(
      purchases: [
        _doc('B-2', PurchaseKind.bill, [_l(1, 100, 20, 20)]),
      ],
      book: book,
      groupOf: (_) => 'standard',
    );
    expect(book.blockers.map((b) => (b.block, b.subject)), [
      (PostingBlock.unmappedRole, 'suppliers'),
    ]);
  });

  test(
    'a taxed line whose deductible share is not qualified blocks its bill',
    () {
      final book = _book();
      final out = purchasePostingsOf(
        purchases: [
          _doc('B-3', PurchaseKind.bill, const [
            PurchaseLine(
              lineNo: 1,
              description: 'x',
              grossCents: 120,
              netCents: 100,
              taxCents: 20,
              taxRatePercent: 20,
            ),
          ]),
        ],
        book: book,
        groupOf: (_) => 'standard',
      );
      expect(out.where((p) => p.kind == PostingKind.supplierBill), isEmpty);
      expect(book.blockers.map((b) => (b.block, b.subject)), [
        (PostingBlock.unclassifiedTax, 'B-3'),
      ]);
    },
  );

  // #2573 — a member's receipt of three lines: cleaning (operating),
  // equipment and a refundable deposit.
  PurchaseLine classed(int no, int net, int tax, String kind) => PurchaseLine(
    lineNo: no,
    description: kind,
    grossCents: net + tax,
    netCents: net,
    taxCents: tax,
    taxRatePercent: tax == 0 ? 0 : 20,
    recoverableTaxCents: tax,
    recognitionKind: kind,
  );
  final mixed = _doc(
    'R-MIX',
    PurchaseKind.memberReceipt,
    [
      classed(1, 10000, 2000, 'operating'),
      classed(2, 20000, 4000, 'asset'),
      classed(3, 5000, 0, 'deposit'),
    ],
    creditor: CreditorKind.member,
  );

  test('equipment and a deposit debit their own roles, not expenses (#2573)', () {
    final book = PostingBook(
      accounts: [
        _account('411', AccountType.asset),
        _account('606', AccountType.expense),
        _account('44566', AccountType.asset),
        _account('2183', AccountType.asset),
        _account('275', AccountType.asset),
      ],
      mappings: [
        _map(BookRole.customers, '411'),
        _map(BookRole.expenses, '606'),
        _map(BookRole.vatInput, '44566'),
        _map(BookRole.fixedAssets, '2183'),
        _map(BookRole.deposits, '275'),
      ],
      issuerSiteId: 'site',
    );
    final out = purchasePostingsOf(
      purchases: [mixed],
      book: book,
      groupOf: (_) => 'standard',
    );
    expect(book.blockers, isEmpty);
    expect(_lines(out.single), [
      '606:D10000',
      '44566:D2000',
      '2183:D20000',
      '44566:D4000',
      '275:D5000',
      '411:C41000',
    ]);
  });

  test('an unmapped asset role blocks its receipt, named, never an expense '
      '(#2573)', () {
    final book = _book();
    purchasePostingsOf(
      purchases: [mixed],
      book: book,
      groupOf: (_) => 'standard',
    );
    expect(
      book.blockers.map((b) => (b.block, b.subject)),
      containsAll([
        (PostingBlock.unmappedRole, 'fixed_assets'),
        (PostingBlock.unmappedRole, 'deposits'),
      ]),
    );
  });

  group('a credit note of 97.59 on a bill of 793.43, the 215 and 982 fixtures', () {
    const note = 'supplierCreditNote 2026-10-12 expenses -9250 vatInput -509 suppliers 9759';

    /// What the books say of the bill, its note and a later bill, with [paid] recorded before the note was applied on 5
    /// November and what the supplier then owes used on the later bill.
    Future<List<String>> booked(int paid, {bool service = false, bool use = false}) async {
      PurchaseDetail doc(String id, PurchaseKind kind, PurchaseLine line) {
        final d = supplierBill(id, DateTime(2026, 10, 12), [line], kind: kind);
        return PurchaseDetail(
          summary: PurchaseSummary(
            id: id, kind: kind, state: kind == PurchaseKind.bill ? PurchaseState.approved : PurchaseState.draft,
            category: '', reference: id, currency: 'EUR', grossCents: line.grossCents,
            originalDate: d.summary.originalDate, supplierId: 'sup-1',
          ),
          revision: 1, lines: d.lines, sources: const [], originalDocumentId: kind == PurchaseKind.bill ? null : 'B',
        );
      }

      final repo = FakePurchaseRepository()
        ..clock = (() => DateTime(2026, 11, 5))
        ..country = service ? 'FR' : ''
        ..addApprovedBill(doc('LATER', PurchaseKind.bill, billLine(79343, 4136, 5.5, 4136, service: service)), 'sup-1')
        ..addApprovedBill(doc('B', PurchaseKind.bill, billLine(79343, 4136, 5.5, 4136, service: service)), 'sup-1', payments: [
          if (paid > 0)
            SettlementAllocation(
              id: 'paid', isReversal: false, amountCents: paid, method: 'cash', reference: '', paidOn: DateTime(2026, 10, 20)),
        ])
        ..add(doc('NOTE', PurchaseKind.creditNote, billLine(9759, 509, 5.5, 509, service: service)));
      await repo.applyCreditNote('ws', 'NOTE', 1, 'apply');
      if (use) {
        final credit = (await repo.fetchSupplierCredits('ws')).single;
        repo.clock = () => DateTime(2026, 12, 3);
        await repo.useSupplierCredit('ws', SupplierCreditCommand(
          creditId: credit.creditId!, obligationId: 'demo-payable-LATER', revision: 1, amountCents: credit.leftCents,
          requestId: 'use'));
      }
      return _entries([for (final d in repo.approvedDocuments()) if (d.summary.id != 'B') d]);
    }

    const later = 'supplierBill 2026-10-12 expenses 75207 vatInput 4136 suppliers -79343';

    test('is booked once, whether its bill was open, partly paid or paid', () async {
      for (final paid in [0, 75000, 79343]) {
        expect(await booked(paid), [later, note], reason: '$paid paid before');
      }
    });

    test('books nothing when what the supplier owes is used', () async {
      expect(await booked(79343, use: true), [later, note]);
    });

    test('for a service gives its tax back whole on the day it was applied, and the use only settles the later bill', () async {
      const waits = 'supplierCreditNote 2026-10-12 expenses -9250 vatPending -509 suppliers 9759';
      const back = 'vatRelease 2026-11-5 vatInput -509 vatPending 509';
      const laterWaits = 'supplierBill 2026-10-12 expenses 75207 vatPending 4136 suppliers -79343';
      for (final paid in [0, 75000, 79343]) {
        expect(await booked(paid, service: true), [laterWaits, waits, back], reason: '$paid paid before');
      }
      expect(await booked(79343, service: true, use: true), [
        laterWaits, 'vatRelease 2026-12-3 vatInput 509 vatPending -509', waits, back,
      ]);
    });
  });

  group('the tax of a supplier\'s bill, the 979_supplier_bill_vat.sql fixture', () {
    test('A: goods deduct with the bill', () {
      expect(_entries([supplierBill('A1', DateTime(2026, 10, 5), [billLine(266400, 44400, 20, 44400)])]), [
        'supplierBill 2026-10-5 expenses 222000 vatInput 44400 suppliers -266400',
      ]);
    });

    test('D: a credit note is booked the other way round, on its own day', () {
      final note = supplierBill('DC', DateTime(2025, 3, 10), [billLine(6000, 1000, 20, 1000)], kind: PurchaseKind.creditNote);
      expect(_entries([note]), ['supplierCreditNote 2025-3-10 expenses -5000 vatInput -1000 suppliers 6000']);
    });

    test('E: a service waits for the money and is released with each payment', () {
      PurchaseDetail e(List<(int, DateTime)> paid) =>
          supplierBill('E', DateTime(2024, 9), [billLine(100000, 16667, 20, 16667, service: true)], paid: paid);
      const bill = 'supplierBill 2024-9-1 expenses 83333 vatPending 16667 suppliers -100000';
      expect(_entries([e(const [])]), [bill]);
      expect(_entries([e([(33333, DateTime(2024, 9, 20)), (66667, DateTime(2024, 11, 10))])]), [
        bill,
        'vatRelease 2024-9-20 vatInput 5556 vatPending -5556',
        'vatRelease 2024-11-10 part 2 vatInput 11111 vatPending -11111',
      ]);
    });

    test('E: in a country without that rule it deducts with the bill', () {
      final ch = supplierBill('ECH', DateTime(2024, 6), [billLine(10810, 810, 8.1, 810, service: true)], waits: false);
      expect(_entries([ch]), ['supplierBill 2024-6-1 expenses 10000 vatInput 810 suppliers -10810']);
    });

    test('HU: without a date it is booked on the day of its approval', () {
      final hu = supplierBill('HU', null, [billLine(1200, 200, 20, 200)], approved: DateTime(2022, 3, 31));
      expect(_entries([hu]), ['supplierBill 2022-3-31 expenses 1000 vatInput 200 suppliers -1200']);
    });

    test('J, O: no rate, no share, or tax two cents off blocks the bill by name; one cent passes', () {
      List<PostingBlocker> blocked(PurchaseLine line) {
        final book = _book();
        final out = purchasePostingsOf(
          purchases: [supplierBill('J', DateTime(2023, 5), [line])], book: book, groupOf: (_) => 'standard');
        expect(out, isEmpty);
        return book.blockers;
      }

      for (final line in [
        billLine(12000, 2000, null, 2000),
        billLine(12000, 2000, 20, null),
        billLine(12000, 2002, 20, 2002),
      ]) {
        final b = blocked(line).single;
        expect((b.block, b.subject), (PostingBlock.unclassifiedTax, 'J'));
      }
      expect(_entries([supplierBill('O', DateTime(2020, 12), [billLine(12000, 2001, 20, 2001)])]), hasLength(1));
    });

    test('KS: another currency is released in the currency of the books', () {
      final ks = supplierBill('KS', DateTime(2024, 5), [billLine(10001, 1667, 20, 1667, service: true)],
          currency: 'CHF', paid: [for (final (c, d) in [(3333, 2), (3333, 3), (3335, 4)]) (c, DateTime(2024, 5, d))]);
      expect(_entries([ks], rates: {'KS': _chf}).skip(1), [
        'vatRelease 2024-5-2 vatInput 500 vatPending -500',
        'vatRelease 2024-5-3 part 2 vatInput 500 vatPending -500',
        'vatRelease 2024-5-4 part 3 vatInput 500 vatPending -500',
      ]);
    });

    test('L: a payment recorded last with the earliest day leaves the others their numbers', () {
      final l = supplierBill('L', DateTime(2021, 7), [billLine(12000, 2000, 20, 2000, service: true)], paid: [
        (3000, DateTime(2021, 7, 10)), (3000, DateTime(2021, 7, 20)), (6000, DateTime(2021, 7, 5)),
      ]);
      expect(_entries([l]).skip(1).toSet(), {
        'vatRelease 2021-7-5 part 3 vatInput 1000 vatPending -1000',
        'vatRelease 2021-7-10 vatInput 500 vatPending -500',
        'vatRelease 2021-7-20 part 2 vatInput 500 vatPending -500',
      });
    });

    test('M: a credit note set against a bill is booked and gives its part back', () {
      final mc = supplierBill('MC', DateTime(2022, 10, 15), [billLine(6000, 1000, 20, 1000, service: true)],
          kind: PurchaseKind.creditNote, paid: [(6000, DateTime(2022, 10, 20))]);
      expect(_entries([mc]), [
        'supplierCreditNote 2022-10-15 expenses -5000 vatPending -1000 suppliers 6000',
        'vatRelease 2022-10-20 vatInput -1000 vatPending 1000',
      ]);
    });

    test('P: money that came before the bill counts with the bill', () {
      final p = supplierBill('P', DateTime(2024, 3, 20), [billLine(12000, 2000, 20, 2000, service: true)], paid: [
        (5000, DateTime(2024, 3, 10)), (3000, DateTime(2024, 3, 20)), (4000, DateTime(2024, 3, 25)),
      ]);
      expect(_entries([p]).skip(1), [
        'vatRelease 2024-3-20 vatInput 1333 vatPending -1333',
        'vatRelease 2024-3-25 part 3 vatInput 667 vatPending -667',
      ]);
    });
  });
}

/// 1 CHF = 0.9 EUR.
final _chf = FxRate(
  base: 'CHF',
  quote: 'EUR',
  rate: ExactDecimal.parse('0.9'),
  source: 'manual',
  date: DateTime(2024, 5),
  version: '1',
);

/// What the rules post for [purchases]: kind, day, number when above 1, then each role with debit less credit.
List<String> _entries(List<PurchaseDetail> purchases, {Map<String, FxRate> rates = const {}}) {
  final book = _book();
  final out = purchasePostingsOf(
    purchases: purchases, book: book, groupOf: (_) => 'standard', functional: 'EUR', rates: rates);
  expect(book.blockers, isEmpty);
  expect(out.every((p) => p.balanced), isTrue);
  return [
    for (final p in out)
      [
        '${p.kind.name} ${p.date.year}-${p.date.month}-${p.date.day}',
        if (p.part > 1) 'part ${p.part}',
        for (final l in p.lines) '${l.role.name} ${l.debit.minor - l.credit.minor}',
      ].join(' '),
  ];
}
