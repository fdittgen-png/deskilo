// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4645 -- the words of the chart of accounts: an entry kind, its rate group named in words, an account's type, and
// what a refused save says.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../../l10n/app_localizations.dart';
import '../../application/save_book_profile.dart';
import '../../domain/book_chart.dart';
import '../../domain/cash_reason.dart';
import '../till_drawer/cash_reason_text.dart';
import '../vat_tax_point_labels.dart';
import '../widgets/vat_rate_editor.dart' show vatGroupName;

/// The entry kind [r] in the reader's words.
String bookRoleLabel(AppLocalizations l10n, BookRole r) => switch (r) {
  BookRole.customers => l10n.bookRoleCustomers,
  BookRole.revenue => l10n.bookRoleRevenue,
  BookRole.bank => l10n.bookRoleBank,
  BookRole.vatOutput => l10n.bookRoleVatOutput,
  BookRole.vatInput => vatWords(l10n).bookRoleVatInput,
  BookRole.expenses => l10n.bookRoleExpenses,
  BookRole.suppliers => l10n.bookRoleSuppliers,
  BookRole.vatPending => l10n.bookRoleVatPending,
  BookRole.writeOff => l10n.bookRoleWriteOff,
  BookRole.cashDiscount => l10n.bookRoleCashDiscount,
  BookRole.clearing => l10n.bookRoleClearing,
  BookRole.fees => l10n.bookRoleFees,
  BookRole.fixedAssets => l10n.bookRoleFixedAssets,
  BookRole.stock => l10n.bookRoleStock,
  BookRole.prepayments => l10n.bookRolePrepayments,
  BookRole.deposits => l10n.bookRoleDeposits,
  BookRole.revenueGoods => l10n.bookRoleRevenueGoods,
  BookRole.purchasesGoods => l10n.bookRolePurchasesGoods,
  BookRole.otherIncome => l10n.bookRoleOtherIncome,
  BookRole.cash => l10n.bookRoleCash,
  BookRole.cardReceipts => l10n.bookRoleCardReceipts,
  BookRole.cashDifference => l10n.bookRoleCashDifference,
  BookRole.ownMoney => l10n.bookRoleOwnMoney,
  BookRole.cashReason => l10n.bookRoleCashReason,
};

/// What a qualifier of the till or of own money says beside [role]: which money waits there, which way it went, or which
/// cash reason it is for, one of the business's own by its name in [reasons]. Null for one without words, such as the name of a payment provider.
String? tillQualifierLabel(
  AppLocalizations l10n,
  BookRole role,
  String qualifier, {
  Iterable<CashReason> reasons = const [],
}) => switch ((role, qualifier)) {
  (BookRole.cardReceipts, 'other') => l10n.bookQualifierOther,
  (BookRole.cardReceipts, 'meal_voucher') => l10n.bookQualifierMealVoucher,
  (BookRole.clearing, 'cash_deposit') => l10n.bookQualifierCashDeposit,
  (BookRole.clearing, 'supplier_bill') => l10n.bookQualifierSupplierBill,
  (BookRole.clearing, 'refused_sale') => l10n.bookQualifierRefusedSale,
  (BookRole.ownMoney, 'in') => l10n.bookQualifierOwnMoneyIn,
  (BookRole.ownMoney, 'out') => l10n.bookQualifierOwnMoneyOut,
  (BookRole.cashReason, final code) => cashReasonText(l10n, code, reasons),
  _ => null,
};

/// The entry kind [role] of the rate group [qualifier] (`reduced` → "Reduced"), named in words; [reasons] name the cash
/// reasons of the business.
String bookKindLabel(
  AppLocalizations l10n,
  BookRole role,
  String? qualifier, {
  Iterable<CashReason> reasons = const [],
}) {
  if (qualifier == null) return bookRoleLabel(l10n, role);
  if ((role, qualifier) == (BookRole.fees, 'bank')) return l10n.expenseCategoryBankCharges; // no provider keeps these
  final group = VatGroup.values.where((g) => g.wire == qualifier).firstOrNull;
  final words = group == null ? tillQualifierLabel(l10n, role, qualifier, reasons: reasons) ?? qualifier : vatGroupName(l10n, group);
  return '${bookRoleLabel(l10n, role)} · $words';
}

/// The entry kind the server names [wire] (`cash`, `clearing:cash_deposit`) in words; one this build has no words for
/// as sent.
String bookWireLabel(AppLocalizations l10n, String wire) {
  final [name, ...rest] = wire.split(':');
  final role = BookRole.values.where((r) => r.wire == name).firstOrNull;
  return role == null ? wire : bookKindLabel(l10n, role, rest.isEmpty ? null : rest.join(':'));
}

/// The account type [t] in the reader's words.
String bookAccountTypeLabel(AppLocalizations l10n, AccountType t) => switch (t) {
  AccountType.asset => l10n.bookTypeAsset,
  AccountType.liability => l10n.bookTypeLiability,
  AccountType.equity => l10n.bookTypeEquity,
  AccountType.income => l10n.bookTypeIncome,
  AccountType.expense => l10n.bookTypeExpense,
};

/// What a save that did not go through says; null for one that did.
String? bookSaveWords(AppLocalizations l10n, BookSaveOutcome outcome) => switch (outcome) {
  BookSaveOutcome.saved => null,
  BookSaveOutcome.stale => l10n.bookStale,
  BookSaveOutcome.codeTaken => l10n.bookAccountCodeTaken,
  BookSaveOutcome.inUse => l10n.bookAccountLocked,
  BookSaveOutcome.periodClosed => l10n.cashReasonsAccountClosed,
  BookSaveOutcome.invalid || BookSaveOutcome.unmapped => l10n.bookChartRefused,
};
