// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Own money of the owner, as `compute_postings` answers it: 5,000.00 put into
// the business, 800.00 taken out, and 120.00 taken out by mistake and undone.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'till_day_postings.dart';

/// The accounts of [ownMoneyPostings]: a book with one own account for each way.
const ownMoneyAccounts = {'1200': 'Bank', '1890': 'Privateinlagen', '1800': 'Privatentnahmen'};

/// The type of each of [ownMoneyAccounts].
const ownMoneyAccountTypes = {
  '1200': AccountType.asset,
  '1890': AccountType.equity,
  '1800': AccountType.equity,
};

/// An entry of [cents] of [kind] on [day]: above zero money that came in.
Map<String, Object?> _moved(String day, String kind, String number, int cents, String currency) {
  final putIn = kind == 'own_money_in';
  return {
    'journal': 'bank', 'date': day, 'kind': kind, 'document_id': '$kind-$number-$cents', 'document_number': number,
    'currency': currency, 'value_date': day, 'bank_reference': number,
    'lines': [
      tillLine('bank', '1200', cents),
      tillLine('own_money', putIn ? '1890' : '1800', -cents, qualifier: putIn ? 'in' : 'out'),
    ],
  };
}

/// What the server answers for the month.
PostingSet ownMoneyAnswer({String currency = 'EUR'}) => PostingSet.fromJson({
  'postings': [
    _moved('2026-12-02', 'own_money_in', 'REF1', 500000, currency),
    _moved('2026-12-14', 'own_money_out', 'REF2', -80000, currency),
    _moved('2026-12-15', 'own_money_out', 'REF3', -12000, currency),
    _moved('2026-12-15', 'own_money_out', 'REF3', 12000, currency),
  ],
  'blockers': const <Object?>[],
});

/// The entries of the month.
List<Posting> ownMoneyPostings({String currency = 'EUR'}) => ownMoneyAnswer(currency: currency).postings;
