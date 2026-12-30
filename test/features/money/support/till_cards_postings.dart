// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Card sales the bank paid, as `compute_postings` answers them: a weekend of
// 420.00 and 310.00 paid with 725.63, of which the bank kept 4.37, and 600.00
// of Tuesday of which 450.00 arrived so far.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'till_day_postings.dart';

/// The accounts of [tillCardsPostings].
const tillCardsAccounts = {
  '1200': 'Bank',
  '1360': 'Card receipts',
  '1776': 'Output tax 19',
  '4970': 'Bank charges',
  '8400': 'Sales 19',
};

/// The type of each of [tillCardsAccounts].
const tillCardsAccountTypes = {
  '1200': AccountType.asset,
  '1360': AccountType.asset,
  '1776': AccountType.liability,
  '4970': AccountType.expense,
  '8400': AccountType.income,
};

/// A closed [day] that sold [net] and its [tax] by card alone.
Map<String, Object?> _sold(String day, String number, int net, int tax, String currency) => {
  'journal': 'other', 'date': day, 'kind': 'till_day', 'document_id': 'close-$number', 'document_number': number,
  'currency': currency, 'receipts': {'first': '$number-1', 'last': '$number-3', 'count': 3},
  'lines': [
    tillLine('card_receipts', '1360', net + tax),
    tillLine('revenue', '8400', -net, qualifier: 'standard'),
    tillLine('vat_output', '1776', -tax, qualifier: 'standard'),
  ],
};

/// An entry of the movement [reference] of [day]: [cents] of [kind], from the account [credit] to [debit].
Map<String, Object?> _moved(
  String day,
  String kind,
  String number,
  int cents, {
  required String reference,
  required (String role, String account) debit,
  required (String role, String account) credit,
  required String currency,
}) => {
  'journal': 'bank', 'date': day, 'kind': kind, 'document_id': '$kind-$number', 'document_number': number,
  'currency': currency, 'value_date': day, 'bank_reference': reference,
  'lines': [tillLine(debit.$1, debit.$2, cents), tillLine(credit.$1, credit.$2, -cents)],
};

/// The three days sold and the two payouts. Sunday had no closing of a till: its entry is found by the day itself.
List<Posting> tillCardsPostings({String currency = 'EUR'}) {
  Map<String, Object?> paid(String day, String number, int cents, String reference) => _moved(
    day, 'till_cards', number, cents,
    reference: reference, debit: ('bank', '1200'), credit: ('card_receipts', '1360'), currency: currency,
  );
  return PostingSet.fromJson({
    'postings': [
      _sold('2026-12-12', 'Z-2026-1', 35294, 6706, currency),
      _sold('2026-12-13', '2026-12-13', 26050, 4950, currency),
      paid('2026-12-14', 'Z-2026-1', 42000, 'REF1'),
      paid('2026-12-14', '2026-12-13', 31000, 'REF1'),
      _moved(
        '2026-12-14', 'bank_cost', 'REF1', 437,
        reference: 'REF1', debit: ('expenses', '4970'), credit: ('bank', '1200'), currency: currency,
      ),
      _sold('2026-12-15', 'Z-2026-2', 50420, 9580, currency),
      paid('2026-12-16', 'Z-2026-2', 45000, 'REF2'),
    ],
    'blockers': const <Object?>[],
  }).postings;
}
