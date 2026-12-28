// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What can be said of goods that cross a border: the app's twin of the server's goods_abroad_answer. The rows between the
// marks of supabase/tests/database/goods_abroad.sql are the table both answer to. Below it the answer as a page reads it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'delivery_term.dart';
import 'goods_sender.dart';

export 'goods_sender.dart';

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

  /// Goods for a business in another member state, without VAT: every fact the law asks for is there.
  freeUnion('free_union'),

  /// Goods that leave the Union, sent by the business, without VAT.
  freeExport('free_export'),

  /// A word this app does not know: it is shown as open and allows nothing.
  unknown('');

  const GoodsAbroadAnswer(this.word);

  /// The word the server writes.
  final String word;

  /// Whether the line can be invoiced, with the home VAT or without.
  bool get invoiced => this == ok || this == freeUnion || this == freeExport;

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
    this.term,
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
      term: DeliveryTerm.of(r.raw('term')),
    );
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

  /// The delivery term of the document, whose sender is proposed to whoever confirms the home VAT; it changes no answer.
  final DeliveryTerm? term;

  /// Whether a line has the answer [answer].
  bool has(GoodsAbroadAnswer answer) => lines.any((l) => l.answer == answer);

  /// Every line can be invoiced.
  bool get ok => lines.every((l) => l.answer.invoiced);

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

/// Where the goods of one line of a document being written go: the country, null for an address that is none of the
/// customer's, and the saved address it was read from.
typedef GoodsGoing = ({String? to, String? addressId});

/// What the server knows of a customer before a document holds goods for them. Every country stands under its one code.
class GoodsAbroadFacts {
  const GoodsAbroadFacts._(this._raw, {
    required this.customerCountry,
    required this.treatment,
    required this.sellerCountry,
    required this.fromCountry,
  });

  /// Reads the answer of `goods_abroad_facts_v1`; null for a server that answers none.
  static GoodsAbroadFacts? of(Object? raw) {
    if (raw is! Map) return null;
    final r = JsonReader.of(raw, context: 'goods abroad facts');
    return GoodsAbroadFacts._(
      raw,
      customerCountry: r.stringOr('customer_country'),
      treatment: r.stringOrNull('treatment') ?? 'auto',
      sellerCountry: r.stringOr('seller_country'),
      fromCountry: r.stringOr('from_country'),
    );
  }

  /// The answer as the server gave it, for who may supply a missing country.
  final Map<Object?, Object?> _raw;

  /// The customer's country, empty for none, and how the customer is taxed.
  final String customerCountry, treatment;

  /// The country the business sells from, and the one its goods leave.
  final String sellerCountry, fromCountry;

  /// What can be said of goods on an invoice written free. It knows no delivery address, so only the customer is asked
  /// about.
  GoodsAbroad ofFreeInvoice() =>
      _answer([(to: sellerCountry, addressId: null)], from: sellerCountry, said: const [], codeOf: (code) => code);

  /// What can be said of the goods of a quote or an order as its form stands: each line goes where [going] says, and [said]
  /// is what was said about the home VAT of the document so far. [codeOf] gives the one code of a country that has two.
  GoodsAbroad ofForm(
    Iterable<GoodsGoing> going, {
    required List<GoodsHomeVatSaid> said,
    required String Function(String code) codeOf,
  }) => _answer(going, from: fromCountry, said: said, codeOf: codeOf);

  /// The answer for goods that leave [from] and go where [going] says.
  GoodsAbroad _answer(
    Iterable<GoodsGoing> going, {
    required String from,
    required List<GoodsHomeVatSaid> said,
    required String Function(String code) codeOf,
  }) {
    final of = GoodsAbroad.of(_raw)!;
    return GoodsAbroad._(
      byPerson: of.byPerson,
      countryMay: of.countryMay,
      addressMay: of.addressMay,
      said: said,
      lines: [
        for (final (:to, :addressId) in going)
          if (codeOf((to ?? '').trim().toUpperCase()) case final goes)
            (
              from: from,
              to: goes,
              addressId: addressId,
              answer: switch (goodsAbroadAnswer(
                customer: customerCountry,
                treatment: treatment,
                seller: sellerCountry,
                way: (from: from, to: goes, said: said.any((s) => s.from == from && s.to == goes)),
                codeOf: codeOf,
              )) {
                GoodsAbroadAnswer.deliveryCountry when to == null => GoodsAbroadAnswer.unknown,
                final answer => answer,
              },
            ),
      ],
    );
  }
}

/// The document whose goods are asked about. An invoice written free is neither a quote nor an order, and a new
/// quote or order is not saved yet: the id is empty, and only a missing country can be supplied.
typedef GoodsDocument = ({String workspaceId, String subjectId, bool isOrder, String id});

/// Writes what a person supplies about goods that cross a border, and reads what no document carries.
abstract interface class GoodsAbroadRepository {
  /// What is known of the customer [subjectId] for goods on a document being written; null where nothing is known.
  Future<GoodsAbroadFacts?> facts(String workspaceId, String subjectId);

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
