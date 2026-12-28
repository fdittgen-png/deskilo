// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What can be said of goods that cross a border: the app's twin of the server's goods_abroad_answer. The rows between the
// marks of supabase/tests/database/goods_abroad.sql are the table both answer to. Below it the answer as a page reads it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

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

/// The way goods take: the country they leave [from], the one they go [to], and whether a person [said] that the home VAT is
/// right for it.
typedef GoodsWay = ({String from, String to, bool said});

/// What can be said of goods for a customer in [customer] with the VAT [treatment], sold from [seller], that go the [way].
/// [codeOf] gives the one code of a country that has two.
GoodsAbroadAnswer goodsAbroadAnswer({
  required String customer,
  required String treatment,
  required String seller,
  required GoodsWay way,
  required String Function(String code) codeOf,
}) {
  String one(String code) => codeOf(code.trim().toUpperCase());
  final home = one(seller);
  if (one(customer).isEmpty) return GoodsAbroadAnswer.customerCountry;
  if (one(customer) != home || !const {'auto', 'domestic'}.contains(treatment)) return GoodsAbroadAnswer.customerAbroad;
  if (one(way.to).isEmpty) return GoodsAbroadAnswer.deliveryCountry;
  if (way.said || (one(way.from) == home && one(way.to) == home)) return GoodsAbroadAnswer.ok;
  return GoodsAbroadAnswer.homeVat;
}

/// Who sends goods that cross a border.
enum GoodsSender {
  business('business'),
  customer('customer'),

  /// A carrier the business ordered.
  carrierBusiness('carrier_business'),

  /// A carrier the customer ordered.
  carrierCustomer('carrier_customer');

  const GoodsSender(this.wire);

  /// The server's word.
  final String wire;

  /// The sender the server calls [word]; null for a word this app does not know.
  static GoodsSender? of(String word) => values.where((s) => s.wire == word).firstOrNull;
}

/// One goods line of the answer: where it goes, and what can be said of it.
typedef GoodsAbroadLine = ({String from, String to, String? addressId, GoodsAbroadAnswer answer});

/// What somebody said about the home VAT of one way.
typedef GoodsHomeVatSaid = ({String from, String to, GoodsSender? sender, String reason, DateTime? on, String by});

/// The answer the server gives for the goods of a quote or an order.
class GoodsAbroad {
  const GoodsAbroad._({
    required this.byPerson,
    required this.countryMay,
    required this.addressMay,
    required this.lines,
    required this.said,
  });

  /// Reads `goods_abroad`; null for a document without goods and for a server that does not answer it.
  static GoodsAbroad? of(Object? raw) {
    if (raw is! Map) return null;
    final r = JsonReader.of(raw, context: 'goods abroad');
    Iterable<JsonReader> each(String key) => switch (raw[key]) {
      final List<Object?> rows => rows.map((row) => JsonReader.of(row, context: 'goods abroad $key')),
      _ => const [],
    };
    return GoodsAbroad._(
      byPerson: r.stringOr('country_by') == 'person',
      countryMay: r.isTrue('country_may'),
      addressMay: r.isTrue('address_may'),
      lines: [
        for (final l in each('lines'))
          (
            from: l.stringOr('from'),
            to: l.stringOr('to'),
            addressId: l.stringOrNull('address_id'),
            answer: GoodsAbroadAnswer.of(l.stringOrNull('answer')),
          ),
      ],
      said: saidOf(r.raw('said')),
    );
  }

  /// What can be said of the goods of an invoice written free, from the [facts] of its customer. Such an invoice knows no
  /// delivery address, so only the customer is asked about. Null for a server that answers no facts.
  static GoodsAbroad? ofFreeInvoice(Object? facts) {
    if (facts is! Map) return null;
    final r = JsonReader.of(facts, context: 'goods abroad facts');
    final home = r.stringOr('seller_country');
    final answer = goodsAbroadAnswer(
      customer: r.stringOr('customer_country'),
      treatment: r.stringOrNull('treatment') ?? 'auto',
      seller: home,
      way: (from: home, to: home, said: false),
      // the facts name every country by its one code already
      codeOf: (code) => code,
    );
    return of({
      ...facts,
      'lines': [
        {'from': home, 'to': home, 'answer': answer.word},
      ],
    });
  }

  /// The records in [raw]: who said that the home VAT is right, each with its way.
  static List<GoodsHomeVatSaid> saidOf(Object? raw) => [
    for (final row in raw is List ? raw : const <Object?>[])
      if (JsonReader.of(row, context: 'goods abroad said') case final s)
        (
          from: s.stringOr('from'),
          to: s.stringOr('to'),
          sender: GoodsSender.of(s.stringOr('sender')),
          reason: s.stringOr('reason'),
          on: DateTime.tryParse(s.stringOr('on')),
          by: s.stringOr('by'),
        ),
  ];

  /// The customer is a person with a profile, who adds a missing country there.
  final bool byPerson;

  /// Whether who reads may give the customer's country, and that of a saved address.
  final bool countryMay, addressMay;
  final List<GoodsAbroadLine> lines;

  /// What was said about the home VAT, the latest of each way.
  final List<GoodsHomeVatSaid> said;

  /// Whether a line has the answer [answer].
  bool has(GoodsAbroadAnswer answer) => lines.any((l) => l.answer == answer);

  /// Every line can be invoiced.
  bool get ok => lines.every((l) => l.answer == GoodsAbroadAnswer.ok);

  /// The ways of the lines somebody still has to confirm, each once.
  Set<({String from, String to})> get waysOpen => {
    for (final l in lines)
      if (l.answer == GoodsAbroadAnswer.homeVat) (from: l.from, to: l.to),
  };

  /// The addresses without a country, each once; null is the customer's own.
  Set<String?> get addressesOpen => {
    for (final l in lines)
      if (l.answer == GoodsAbroadAnswer.deliveryCountry) l.addressId,
  };
}

/// The document whose goods are asked about. An invoice written free is neither a quote nor an order: its id is empty, and
/// only its customer can be given a country.
typedef GoodsDocument = ({String workspaceId, String subjectId, bool isOrder, String id});

/// Writes what a person supplies about goods that cross a border, and reads what no document carries.
abstract interface class GoodsAbroadRepository {
  /// What can be said of goods on an invoice written free for the customer [subjectId]; null where nothing is known.
  Future<GoodsAbroad?> ofFreeInvoice(String workspaceId, String subjectId);

  /// Who said that the home VAT is right for the goods of the invoice [invoiceId], for who issues invoices or sees the
  /// finances; everybody else is refused.
  Future<List<GoodsHomeVatSaid>> saidOnInvoice(String workspaceId, String invoiceId);

  /// Records that the home VAT is right for the goods of [document] that go the way [from] to [to].
  Future<void> sayHomeVat(
    GoodsDocument document, {
    required String from,
    required String to,
    required GoodsSender? sender,
    required String reason,
  });

  /// Gives the customer of [document] the [country] its record lacks, or its saved address [addressId].
  Future<void> giveCountry(GoodsDocument document, String country, {String? addressId});
}
