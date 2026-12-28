// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What can be said of goods that cross a border: the app's twin of the server's goods_abroad_answer. The rows between the
// marks of supabase/tests/database/goods_abroad.sql are the table both answer to.

/// The answer for the goods of one line of a document.
enum GoodsAbroadAnswer {
  /// The line can be invoiced.
  ok('ok'),

  /// The customer's record says no country.
  customerCountry('customer_country'),

  /// The customer is in another country, or is not taxed as one at home: no invoice for goods yet.
  customerAbroad('customer_abroad'),

  /// The address the goods go to says no country.
  deliveryCountry('delivery_country'),

  /// The goods of a customer at home change hands or end in another country, and nobody said that the home VAT is right.
  homeVat('home_vat'),

  /// A word this app does not know: it is shown as open and allows nothing.
  unknown('');

  const GoodsAbroadAnswer(this.word);

  /// The word the server writes.
  final String word;

  /// The answer behind [word].
  static GoodsAbroadAnswer of(String? word) => values.firstWhere((a) => a.word == word, orElse: () => unknown);
}

/// What can be said of goods for a customer in [customer] with the VAT [treatment], sold from [seller], that leave [from] and
/// go to [to]; [said] when a person said that the home VAT is right for this way. [codeOf] gives the one code of a country
/// that has two.
GoodsAbroadAnswer goodsAbroadAnswer({
  required String customer,
  required String treatment,
  required String seller,
  required String from,
  required String to,
  required bool said,
  required String Function(String code) codeOf,
}) {
  String one(String code) => codeOf(code.trim().toUpperCase());
  final home = one(seller);
  if (one(customer).isEmpty) return GoodsAbroadAnswer.customerCountry;
  if (one(customer) != home || !const {'auto', 'domestic'}.contains(treatment)) return GoodsAbroadAnswer.customerAbroad;
  if (one(to).isEmpty) return GoodsAbroadAnswer.deliveryCountry;
  if (said || (one(from) == home && one(to) == home)) return GoodsAbroadAnswer.ok;
  return GoodsAbroadAnswer.homeVat;
}
