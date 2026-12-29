// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The accounts the suggested charts name for the money of the till. A country
// whose usual chart has no agreed number for one of them names none: the person
// chooses that account, and an export that needs it says so.
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/presentation/books/suggested_chart_task.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// The chart suggested to a business in [country].
List<SuggestedAccount> _chart(String country) => suggestedAccounts(
  workspaceId: 'ws',
  issuerSiteId: 's1',
  countryCode: country,
  regime: VatRegime.vatRegistered,
);

/// Whether [a] is an account for the money of the till.
bool _ofTheTill(SuggestedAccount a) =>
    {BookRole.cash, BookRole.cardReceipts, BookRole.cashDifference}.contains(a.role) || a.qualifier == 'cash_deposit';

/// The accounts [suggested] names for the till, by what each is for.
Map<String, String> _till(List<SuggestedAccount> suggested) => {
  for (final a in suggested)
    if (_ofTheTill(a)) a.qualifier == null ? a.role.wire : '${a.role.wire}:${a.qualifier}': a.account.code,
};

/// What each chart names; the last is the shared one of a country without its own.
const _named = <String, Map<String, String>>{
  'DE': {'cash': '1000', 'card_receipts': '1363', 'cash_difference': '2300', 'clearing:cash_deposit': '1364'},
  'AT': {'cash': '1000', 'card_receipts': '1363', 'cash_difference': '2300', 'clearing:cash_deposit': '1364'},
  'CH': {'cash': '1000', 'card_receipts': '1045', 'cash_difference': '6590', 'clearing:cash_deposit': '1093'},
  'FR': {'cash': '531000', 'card_receipts': '511500', 'cash_difference': '658000', 'clearing:cash_deposit': '580000'},
  'BE': {'cash': '570', 'card_receipts': '580002', 'clearing:cash_deposit': '580'},
  'LU': {'cash': '516', 'clearing:cash_deposit': '517'},
  'ES': {'cash': '570', 'cash_difference': '659'},
  'NL': {'cash': '1000', 'cash_difference': '4920'},
  'PT': {'cash': '11'},
  'GB': {'cash': '1235', 'card_receipts': '1250', 'cash_difference': '8206'},
  'IE': {'cash': '1235', 'card_receipts': '1250', 'cash_difference': '8206'},
  'IT': {},
  'CA': {},
  'PL': {'cash': '1010', 'card_receipts': '1260', 'cash_difference': '6910', 'clearing:cash_deposit': '1020'},
};

void main() {
  for (final MapEntry(key: country, value: accounts) in _named.entries) {
    test('$country: the chart names the till accounts its sources agree on, and no other', () {
      final suggested = _chart(country);
      expect(_till(suggested), accounts);
      final till = {for (final a in suggested) if (_ofTheTill(a)) a.account.code};
      final others = {for (final a in suggested) if (!_ofTheTill(a)) a.account.code};
      expect(till.intersection(others), isEmpty, reason: 'one account for two things');
    });
  }

  test('a business that has its chart is offered these accounts and nothing else', () {
    final suggested = _chart('FR');
    final before = [for (final a in suggested) if (!_ofTheTill(a)) a];
    final own = [for (final (i, a) in before.indexed) _saved(a.account, 'a$i')];
    final mappings = [
      for (final (i, a) in before.indexed)
        BookMapping(
          id: 'm$i', workspaceId: 'ws', issuerSiteId: 's1', role: a.role, qualifier: a.qualifier, accountId: 'a$i',
          effectiveFrom: DateTime.utc(2026), revision: 1,
        ),
    ];
    expect(_till(missingSuggested(suggested, own, mappings)), _named['FR']);
    expect(missingSuggested(suggested, own, mappings), hasLength(4));
  });
}

/// [draft] as the business saved it under [id].
BookAccount _saved(BookAccount draft, String id) => BookAccount(
  id: id, workspaceId: draft.workspaceId, issuerSiteId: draft.issuerSiteId, code: draft.code, name: draft.name,
  type: draft.type, isPosting: true, origin: draft.origin, revision: 1,
);
