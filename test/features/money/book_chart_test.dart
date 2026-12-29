// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1869 B — the chart of accounts of one issuer and the accounts each
// posting role maps to: codes are strings (leading zeroes kept), an
// account's type and whether it posts are distinct facts, a role maps
// only to a posting account of a type that fits it, mappings are
// versioned from a date, and a local book cannot start before its
// required roles are mapped. Expectations written by hand.
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

BookAccount account(
  String id,
  String code,
  AccountType type, {
  bool posting = true,
  String issuer = 's1',
}) => BookAccount(
  id: id,
  workspaceId: 'ws',
  issuerSiteId: issuer,
  code: code,
  name: 'Account $code',
  type: type,
  isPosting: posting,
  origin: AccountOrigin.manual,
  revision: 1,
);

BookMapping mapping(
  BookRole role,
  String accountId,
  DateTime from, {
  String issuer = 's1',
}) => BookMapping(
  id: '${role.name}-$from',
  workspaceId: 'ws',
  issuerSiteId: issuer,
  role: role,
  accountId: accountId,
  effectiveFrom: from,
  revision: 1,
);

void main() {
  group('accounts', () {
    test('a code is a string: leading zeroes survive', () {
      final a = account('a', '0411', AccountType.asset);
      expect(validateBookAccount(a), isEmpty);
      expect(BookAccount.fromJson(a.toJson()).code, '0411');
    });

    test('a code is short and plain; a name is not empty', () {
      expect(validateBookAccount(account('a', '41 1', AccountType.asset)), [
        BookAccountProblem.invalidCode,
      ]);
      expect(validateBookAccount(account('a', '', AccountType.asset)), [
        BookAccountProblem.invalidCode,
      ]);
      expect(
        validateBookAccount(
          const BookAccount(
            id: 'a',
            workspaceId: 'ws',
            issuerSiteId: 's1',
            code: '411',
            name: ' ',
            type: AccountType.asset,
            isPosting: true,
            origin: AccountOrigin.manual,
            revision: 0,
          ),
        ),
        [BookAccountProblem.nameMissing],
      );
    });
  });

  group('mappings', () {
    test('a qualified role is its base and its qualifier, and answers only '
        'for that qualifier (#2365, 0517)', () {
      final qualified = BookMapping.fromJson(const {
        'id': 'q',
        'workspace_id': 'ws',
        'issuer_site_id': 'site',
        'role': 'revenue:standard',
        'account_id': 'acc-706',
        'effective_from': '2026-01-01',
        'revision': 1,
      });
      expect(qualified.role, BookRole.revenue);
      expect(qualified.qualifier, 'standard');
      final base = BookMapping.fromJson(const {
        'id': 'b',
        'workspace_id': 'ws',
        'issuer_site_id': 'site',
        'role': 'write_off',
        'account_id': 'acc-654',
        'effective_from': '2026-01-01',
        'revision': 1,
      });
      expect(base.role, BookRole.writeOff);
      expect(base.qualifier, isNull);
      expect(
        mappingOn([qualified], 'site', BookRole.revenue, DateTime(2026, 6)),
        isNull,
        reason: 'the bare revenue role is not mapped by revenue:standard',
      );
      expect(
        mappingOn([base], 'site', BookRole.writeOff, DateTime(2026, 6))?.id,
        'b',
      );
    });

    final accounts = [
      account('cust', '411000', AccountType.asset),
      account('rev', '706000', AccountType.income),
      account('bank', '512000', AccountType.asset),
      account('group', '41', AccountType.asset, posting: false),
      account('other', '411000', AccountType.asset, issuer: 's2'),
    ];

    test('a role maps to a posting account of a type that fits it', () {
      expect(mappingProblem(BookRole.customers, accounts[0], 's1'), isNull);
      expect(
        mappingProblem(BookRole.revenue, accounts[0], 's1'),
        BookMappingProblem.typeMismatch,
      );
      expect(
        mappingProblem(BookRole.customers, accounts[3], 's1'),
        BookMappingProblem.notPosting,
      );
      expect(
        mappingProblem(BookRole.customers, accounts[4], 's1'),
        BookMappingProblem.otherIssuer,
        reason: 'one issuer never books into another issuer\'s chart',
      );
    });

    test('the mapping in force is the latest by the day, per issuer', () {
      final versions = [
        mapping(BookRole.revenue, 'rev', DateTime(2026)),
        mapping(BookRole.revenue, 'rev2', DateTime(2026, 7)),
        mapping(BookRole.revenue, 'x', DateTime(2025), issuer: 's2'),
      ];
      expect(
        mappingOn(
          versions,
          's1',
          BookRole.revenue,
          DateTime(2026, 6, 30),
        )?.accountId,
        'rev',
      );
      expect(
        mappingOn(
          versions,
          's1',
          BookRole.revenue,
          DateTime(2026, 7),
        )?.accountId,
        'rev2',
      );
      expect(
        mappingOn(versions, 's1', BookRole.revenue, DateTime(2025, 6)),
        isNull,
      );
    });

    test('a local book needs customers, revenue and bank mapped', () {
      final day = DateTime(2026, 7);
      expect(missingForLocalBook(const [], 's1', day), [
        BookRole.customers,
        BookRole.revenue,
        BookRole.bank,
      ]);
      final mapped = [
        mapping(BookRole.customers, 'cust', DateTime(2026)),
        mapping(BookRole.revenue, 'rev', DateTime(2026)),
        mapping(BookRole.bank, 'bank', DateTime(2026, 8)),
      ];
      expect(missingForLocalBook(mapped, 's1', day), [
        BookRole.bank,
      ], reason: 'a mapping from August does not cover July');
      expect(missingForLocalBook(mapped, 's2', day), [
        BookRole.customers,
        BookRole.revenue,
        BookRole.bank,
      ]);
    });
  });

  test('the suggested chart is a set of drafts to review, each proposed '
      'for the role the engine books (#2365)', () {
    final drafts = suggestedAccounts(
      workspaceId: 'ws',
      issuerSiteId: 's1',
      countryCode: 'FR',
      regime: VatRegime.vatRegistered,
    );
    expect(
      drafts.map(
        (d) => (d.account.code, d.account.type, d.role, d.qualifier),
      ),
      [
        ('411000', AccountType.asset, BookRole.customers, null),
        ('706000', AccountType.income, BookRole.revenue, null),
        ('512000', AccountType.asset, BookRole.bank, null),
        ('445710', AccountType.liability, BookRole.vatOutput, null),
        ('606000', AccountType.expense, BookRole.expenses, null),
        ('401000', AccountType.liability, BookRole.suppliers, null),
        ('445660', AccountType.asset, BookRole.vatInput, null),
        ('654000', AccountType.expense, BookRole.writeOff, null),
        ('445712', AccountType.liability, BookRole.vatOutput, 'intermediate'),
        ('445713', AccountType.liability, BookRole.vatOutput, 'reduced'),
        ('445740', AccountType.liability, BookRole.vatPending, null),
        ('707000', AccountType.income, BookRole.revenueGoods, null),
        ('607000', AccountType.expense, BookRole.purchasesGoods, null),
        ('517100', AccountType.asset, BookRole.clearing, 'stripe'),
        ('517101', AccountType.asset, BookRole.clearing, 'paypal'),
        ('517102', AccountType.asset, BookRole.clearing, 'mollie'),
        ('627800', AccountType.expense, BookRole.fees, 'stripe'),
        ('627801', AccountType.expense, BookRole.fees, 'paypal'),
        ('627802', AccountType.expense, BookRole.fees, 'mollie'),
        ('768000', AccountType.income, BookRole.otherIncome, null),
        ('531000', AccountType.asset, BookRole.cash, null),
        ('511500', AccountType.asset, BookRole.cardReceipts, null),
        ('658000', AccountType.expense, BookRole.cashDifference, null),
        ('580000', AccountType.asset, BookRole.clearing, 'cash_deposit'),
      ],
    );
    expect(
      drafts.every((d) => d.account.origin == AccountOrigin.suggested),
      isTrue,
    );
    expect(
      drafts.every((d) => d.account.revision == 0),
      isTrue,
      reason: 'nothing saved until someone asks for it',
    );
    expect(
      [
        for (final d in suggestedAccounts(
          workspaceId: 'ws',
          issuerSiteId: 's1',
          countryCode: 'DE',
          regime: VatRegime.notSubject,
        ))
          d.account.code,
      ],
      ['10000', '8400', '1200', '4900', '70000', '2400', '8300', '1360', '1361', '1362', '4970', '4971', '4972', '2650', '1000', '1363', '2300', '1364'],
      reason: 'no tax account where no VAT is charged',
    );
  });
}
