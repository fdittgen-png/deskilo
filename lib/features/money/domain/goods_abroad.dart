// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server answers for the goods of a document that cross a border, as a page reads it, and the same answer for a
// document being written. The rule itself stands in goods_abroad_answer.dart.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show euCountryCode;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;

import 'customer_vat_number.dart' show CustomerVatId;
import 'delivery_term.dart';
import 'goods_abroad_answer.dart';

export 'goods_abroad_answer.dart';
export 'goods_proof.dart';

/// One goods line of the answer: its number, where it goes, what can be said of it and, for a customer abroad, all that it lacks.
typedef GoodsAbroadLine = ({
  int no,
  String from,
  String to,
  String? addressId,
  GoodsAbroadAnswer answer,
  List<GoodsAbroadAnswer> missing,
});

/// What the answer says of the sale to a customer abroad: its VAT number, the state of its check and who sends the goods.
typedef GoodsSaleSaid = ({String vatId, String check, GoodsSender? sender});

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
    this.sale,
    this.customerCountry = '',
    this.sellerCountry = '',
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
            no: l.intOrNull('no') ?? 0,
            from: l.stringOr('from'),
            to: l.stringOr('to'),
            addressId: l.stringOrNull('address_id'),
            answer: GoodsAbroadAnswer.of(l.stringOrNull('answer')),
            missing: [for (final word in l.strings('missing')) GoodsAbroadAnswer.of(word)],
          ),
      ],
      said: saidOf(r.raw('said')),
      term: DeliveryTerm.of(r.raw('term')),
      sale: switch (r.raw('sale')) {
        final Map<Object?, Object?> sale => _saleOf(JsonReader.of(sale, context: 'goods abroad sale')),
        _ => null,
      },
      customerCountry: r.stringOr('customer_country'),
      sellerCountry: r.stringOr('seller_country'),
    );
  }

  /// The facts of the sale in [r].
  static GoodsSaleSaid _saleOf(JsonReader r) => (
    vatId: r.stringOr('vat_id'),
    check: r.stringOr('check'),
    sender: GoodsSender.of(r.stringOr('sender')),
  );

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

  /// What is known of the sale to a customer abroad; null for one at home and for a document being written.
  final GoodsSaleSaid? sale;

  /// The country of the customer and that of the business, '' where the answer says none.
  final String customerCountry, sellerCountry;

  /// Whether a line has the answer [answer], or lacks that fact beside others.
  bool has(GoodsAbroadAnswer answer) => lines.any((l) => l.answer == answer || l.missing.contains(answer));

  /// Whether nothing that somebody fills in lets a line be invoiced.
  bool get refused => lines.any((l) => l.answer.refused);

  /// The reasons of the refused lines, each once.
  Set<GoodsAbroadAnswer> get reasons => {
    for (final l in lines)
      if (l.answer.refused) l.answer,
  };

  /// The countries goods go to without VAT by the answer [free], each once.
  Set<String> freeTo(GoodsAbroadAnswer free) => {
    for (final l in lines)
      if (l.answer == free) l.to,
  };

  /// The customer's VAT number goods are without VAT with, checked and valid; null while none are.
  String? get freeVatId => switch (sale) {
    (:final vatId, check: 'valid', sender: _) when vatId.isNotEmpty && freeTo(GoodsAbroadAnswer.freeUnion).isNotEmpty => vatId,
    _ => null,
  };

  /// This answer as the invoice made from the document gives it, whose check named [missing]. An invoice asks more than the
  /// document it comes from, a check of the number made on its own day say, so a line that was free here waits for that too.
  /// The lines of an invoice are numbered anew, so what it lacks counts for every free line.
  GoodsAbroad forInvoice(Iterable<String> missing) {
    final open = {
      for (final key in missing)
        if (_goodsWord.firstMatch(key)?.group(1) case final word?)
          if (GoodsAbroadAnswer.of(word) case final fact when fact != GoodsAbroadAnswer.unknown) fact,
    }.toList();
    if (open.isEmpty) return this;
    return GoodsAbroad._(
      byPerson: byPerson,
      countryMay: countryMay,
      addressMay: addressMay,
      lines: [
        for (final l in lines)
          if (l.answer == GoodsAbroadAnswer.freeUnion || l.answer == GoodsAbroadAnswer.freeExport)
            (no: l.no, from: l.from, to: l.to, addressId: l.addressId, answer: open.first, missing: open)
          else
            l,
      ],
      said: said,
      term: term,
      sale: sale,
      customerCountry: customerCountry,
      sellerCountry: sellerCountry,
    );
  }

  static final _goodsWord = RegExp(r'^line_\d+_goods_(\w+)$');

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
    required this.vatIds,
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
      vatIds: r.objects('vat_ids', (n) => (vatId: n.stringOr('vat_id'), country: n.stringOr('country'))),
    );
  }

  /// The answer as the server gave it, for who may supply a missing country.
  final Map<Object?, Object?> _raw;

  /// The customer's country, empty for none, and how the customer is taxed.
  final String customerCountry, treatment;

  /// The country the business sells from, and the one its goods leave.
  final String sellerCountry, fromCountry;

  /// Every VAT number a document of the customer can be sold with, the first one of the record first.
  final List<CustomerVatId> vatIds;

  /// What can be said of goods on an invoice written free. It knows no delivery address, so only the customer is asked
  /// about.
  GoodsAbroad ofFreeInvoice() =>
      _answer([(to: sellerCountry, addressId: null)], from: sellerCountry, said: const [], codeOf: (code) => code);

  /// Whether an order for this customer can invoice goods sent to the customer's country, by the rules [taxes] and the VAT
  /// [regime] of the business: what is still missing the order says itself.
  bool orderCan(TaxReferenceSet taxes, String regime) =>
      goodsAbroadAnswer(
        customer: customerCountry,
        treatment: treatment,
        seller: sellerCountry,
        way: (from: fromCountry, to: customerCountry, said: false),
        codeOf: (code) => euCountryCode(code, reference: taxes),
        abroad: (taxes: taxes, regime: regime, sale: null),
      ) ==
      GoodsAbroadAnswer.afterSaving;

  /// What can be said of the goods of a quote or an order as its form stands: each line goes where [going] says, and [said]
  /// is what was said about the home VAT of the document so far. [codeOf] gives the one code of a country that has two. A
  /// customer abroad is asked about by the rules [abroad]; the facts of the sale are the server's, so what they decide is said
  /// after saving and never guessed here.
  GoodsAbroad ofForm(
    Iterable<GoodsGoing> going, {
    required List<GoodsHomeVatSaid> said,
    required String Function(String code) codeOf,
    GoodsAbroadRules? abroad,
  }) => _answer(going, from: fromCountry, said: said, codeOf: codeOf, abroad: abroad);

  /// The answer for goods that leave [from] and go where [going] says.
  GoodsAbroad _answer(
    Iterable<GoodsGoing> going, {
    required String from,
    required List<GoodsHomeVatSaid> said,
    required String Function(String code) codeOf,
    GoodsAbroadRules? abroad,
  }) {
    final of = GoodsAbroad.of(_raw)!;
    return GoodsAbroad._(
      byPerson: of.byPerson,
      countryMay: of.countryMay,
      addressMay: of.addressMay,
      said: said,
      customerCountry: customerCountry,
      sellerCountry: sellerCountry,
      lines: [
        for (final (i, (:to, :addressId)) in going.indexed)
          if (codeOf((to ?? '').trim().toUpperCase()) case final goes)
            (
              no: i + 1,
              from: from,
              to: goes,
              addressId: addressId,
              missing: const [],
              answer: switch (goodsAbroadAnswer(
                customer: customerCountry,
                treatment: treatment,
                seller: sellerCountry,
                way: (from: from, to: goes, said: said.any((s) => s.from == from && s.to == goes)),
                codeOf: codeOf,
                abroad: abroad,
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
