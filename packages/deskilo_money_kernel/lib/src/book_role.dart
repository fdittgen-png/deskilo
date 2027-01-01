// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3376 -- the account types and the roles a posting books to: the vocabulary
// of the posting model, with no chart, no tax reference and no application
// type behind it.

enum AccountType { asset, liability, equity, income, expense }

/// What a posting needs an account for.
enum BookRole {
  customers('customers', AccountType.asset),
  revenue('revenue', AccountType.income),
  bank('bank', AccountType.asset),
  vatOutput('vat_output', AccountType.liability),

  /// #2357 — deductible VAT on expenses (FR 44566, DE 1576/1406).
  vatInput('vat_input', AccountType.asset),
  expenses('expenses', AccountType.expense),

  /// #2365 (0517) — the bases the posting contract adds: what the space
  /// owes its suppliers, output tax not yet due, the written-off rest of a
  /// receivable, a discount granted, money in transit at a payment provider
  /// and that provider's fees.
  suppliers('suppliers', AccountType.liability),
  vatPending('vat_pending', AccountType.liability),
  writeOff('write_off', AccountType.expense),
  cashDiscount('cash_discount', AccountType.expense),
  clearing('clearing', AccountType.asset),
  fees('fees', AccountType.expense),

  /// #2573 — what a purchase line bought when it is not an operating cost:
  /// long-lasting equipment, goods for resale, a prepayment, a refundable
  /// deposit. Unmapped, the purchase blocks instead of booking an expense.
  fixedAssets('fixed_assets', AccountType.asset),
  stock('stock', AccountType.asset),
  prepayments('prepayments', AccountType.asset),
  deposits('deposits', AccountType.asset),

  /// Goods sold and goods bought for resale, apart from services and running
  /// costs. Never required: unmapped, a sale books to [revenue] and a
  /// purchase to [stock].
  revenueGoods('revenue_goods', AccountType.income),
  purchasesGoods('purchases_goods', AccountType.expense),

  /// Income without an invoice, such as the interest of the bank. Never
  /// required: unmapped, it books to [revenue].
  otherIncome('other_income', AccountType.income),

  /// The drawer of the till, the card receipts a provider still owes, and
  /// what a count found more or less than expected. Only an entry of the
  /// till needs them: a business without a till is never asked.
  cash('cash', AccountType.asset),
  cardReceipts('card_receipts', AccountType.asset),
  cashDifference('cash_difference', AccountType.expense),

  /// The owner's own money in the business: capital, or what the business
  /// owes its partners, by the legal form. A book may keep one account for
  /// what is put in (qualifier `in`) and one for what is taken out (`out`).
  /// Only a movement booked as own money needs it.
  ownMoney('own_money', AccountType.equity),

  /// A reason of cash put into or taken out of the drawer, always with the reason's code as its qualifier: an owner's
  /// withdrawal is equity, a purchase a cost. Never required: unmapped, the money waits on [clearing].
  cashReason('cash_reason', AccountType.equity);

  const BookRole(this.wire, this.type);
  final String wire;

  /// The only account type this role may book to; for [cashReason] and [ownMoney] the usual one ([takes] says what fits).
  final AccountType type;

  /// Whether an account of [given] type fits this role. The money of a cash reason goes anywhere but to revenue: it is no
  /// sale. Own money is no result either way: it goes to capital or to a debt.
  bool takes(AccountType given) => switch (this) {
    cashReason => given != AccountType.income,
    ownMoney => given == AccountType.equity || given == AccountType.liability,
    _ => given == type,
  };

  /// The roles that stand by themselves; [cashReason] is only ever mapped for one reason.
  static final List<BookRole> standing = List.unmodifiable(values.where((r) => r != cashReason));

  /// The role of [wire], or null when this build does not know it (#3884):
  /// a newer server's role is never read as another one.
  static BookRole? tryFromWire(String? wire) {
    for (final v in values) {
      if (v.wire == wire) return v;
    }
    return null;
  }
}
