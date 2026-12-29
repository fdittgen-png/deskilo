// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day at the till of the issue's table as `compute_postings` answers it:
// 90.00 in cash and 39.70 by card, goods at 19 % and at 7 %, and a drawer that
// holds 2.00 less than it should.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// One line as the server writes it: above zero a debit, below a credit.
Map<String, Object?> tillLine(String role, String account, int amount, {String? qualifier}) => {
  'role': role,
  'qualifier': qualifier,
  'account_code': account,
  'debit_cents': amount > 0 ? amount : 0,
  'credit_cents': amount < 0 ? -amount : 0,
};

/// The accounts the tests bring: the shipped charts are not asked.
const tillAccounts = {
  '1000': 'Cash',
  '1360': 'Card receipts',
  '1400': 'Customers',
  '1776': 'Output tax 19',
  '1771': 'Output tax 7',
  '8400': 'Sales 19',
  '8300': 'Sales 7',
  '4900': 'Cash differences',
};

/// The type of each of [tillAccounts].
const tillAccountTypes = {
  '1000': AccountType.asset,
  '1360': AccountType.asset,
  '1400': AccountType.asset,
  '1776': AccountType.liability,
  '1771': AccountType.liability,
  '8400': AccountType.income,
  '8300': AccountType.income,
  '4900': AccountType.expense,
};

/// The closed day in [currency].
Map<String, Object?> tillDayJson({String currency = 'EUR'}) => {
  'journal': 'other',
  'date': '2026-12-12',
  'kind': 'till_day',
  'document_id': 'close-1',
  'document_number': 'Z-2026-1',
  'currency': currency,
  'receipts': {'first': 'T-1', 'last': 'T-7', 'count': 7},
  'lines': [
    tillLine('cash', '1000', 9000),
    tillLine('card_receipts', '1360', 3970),
    tillLine('revenue', '8400', -10000, qualifier: 'standard'),
    tillLine('vat_output', '1776', -1900, qualifier: 'standard'),
    tillLine('revenue', '8300', -1000, qualifier: 'reduced'),
    tillLine('vat_output', '1771', -70, qualifier: 'reduced'),
    tillLine('cash_difference', '4900', 200),
    tillLine('cash', '1000', -200),
  ],
};

/// A correction of 11.90 on the next Monday, booked for the Saturday it is
/// about once that month was closed, and the money given back in another way.
List<Map<String, Object?>> tillCorrectionJson({String currency = 'EUR'}) => [
  {
    'journal': 'other',
    'date': '2026-12-14',
    'kind': 'till_correction',
    'document_id': 'correction-1',
    'document_number': 'T-8',
    'currency': currency,
    'sold_on': '2026-11-30',
    'lines': [
      tillLine('revenue', '8400', 1000, qualifier: 'standard'),
      tillLine('vat_output', '1776', 190, qualifier: 'standard'),
      tillLine('customers', '1400', -1190),
    ],
  },
  {
    'journal': 'other',
    'date': '2026-12-14',
    'kind': 'till_refund',
    'document_id': 'refund-1',
    'document_number': 'T-8',
    'currency': currency,
    'lines': [
      tillLine('customers', '1400', 1190),
      tillLine('card_receipts', '1360', -1190),
    ],
  },
];

/// The accounts of [tillMoneyPostings], beside those of the day.
const tillMoneyAccounts = {'1200': 'Bank', '1590': 'Money in transit', '1600': 'Suppliers'};

/// The type of each of [tillMoneyAccounts].
const tillMoneyAccountTypes = {
  '1200': AccountType.asset,
  '1590': AccountType.asset,
  '1600': AccountType.liability,
};

/// The supplier the drawer paid, by the document of the bill.
const tillMoneyParties = {'bill-1': PostingParty(kind: 'supplier', number: '1', name: 'Bakery')};

/// The till's money that is matched: 100.00 brought to the bank that arrived
/// there, and a bill of 35.00 paid from the drawer. Both meet the day of the
/// till on money in transit; the bill never names the bank.
List<Posting> tillMoneyPostings({String currency = 'EUR'}) => PostingSet.fromJson({
  'postings': [
    {
      'journal': 'bank',
      'date': '2026-12-14',
      'kind': 'till_deposit',
      'document_id': 'match-1',
      'document_number': 'Z-2026-1',
      'currency': currency,
      'value_date': '2026-12-14',
      'bank_reference': 'REF1',
      'lines': [
        tillLine('bank', '1200', 10000),
        tillLine('clearing', '1590', -10000, qualifier: 'cash_deposit'),
      ],
    },
    {
      'journal': 'bank',
      'date': '2026-12-12',
      'kind': 'supplier_payment',
      'document_id': 'bill-1',
      'document_number': 'B-7',
      'currency': currency,
      'lines': [
        tillLine('suppliers', '1600', 3500),
        tillLine('clearing', '1590', -3500, qualifier: 'supplier_bill'),
      ],
    },
  ],
  'blockers': const <Object?>[],
}).postings;

/// The day, the correction and the money given back, read as the app reads
/// them.
List<Posting> tillPostings({String currency = 'EUR'}) => PostingSet.fromJson({
  'postings': [tillDayJson(currency: currency), ...tillCorrectionJson(currency: currency)],
  'blockers': const <Object?>[],
}).postings;
