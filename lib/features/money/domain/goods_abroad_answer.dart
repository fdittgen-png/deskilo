// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What can be said of goods that cross a border: the app's twin of the server's goods_abroad_answer and goods_free_missing. The
// rows between the marks of supabase/tests/database/goods_abroad.sql and goods_free_of_vat.sql are the tables both answer to.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:meta/meta.dart';

import '../../../core/country/postal_geography.dart';
import 'goods_sender.dart';

export 'goods_sender.dart';

/// The answer for the goods of one line of a document, or one fact its goods lack.
enum GoodsAbroadAnswer {
  /// The line can be invoiced.
  ok('ok'),

  /// The customer's record says no country.
  customerCountry('customer_country'),

  /// The customer is in another country, or is not taxed as one at home, and there is no rule for it: no invoice for goods.
  customerAbroad('customer_abroad', refused: true),

  /// The address the goods go to says no country.
  deliveryCountry('delivery_country'),

  /// The goods of a customer at home change hands or end in another country, and nobody said that the home VAT is right.
  homeVat('home_vat'),

  /// Goods for a business in another member state, without VAT: every fact the law asks for is there.
  freeUnion('free_union'),

  /// Goods that leave the Union, sent by the business, without VAT.
  freeExport('free_export'),

  /// Nobody said who sends the goods, or what was said does not fit the delivery term.
  sender('sender'),

  /// The place the goods leave from has no usable postal code.
  fromPostalCode('from_postal_code'),

  /// The place the goods go to has no usable postal code.
  postalCode('postal_code'),

  /// Nobody said whether the customer is a business.
  buyerCapacity('buyer_capacity'),

  /// The customer has no VAT number.
  buyerVatId('buyer_vat_id'),

  /// The customer's VAT number is one of the seller's own country.
  vatIdHome('vat_id_home'),

  /// The customer's VAT number is of no country of the Union.
  vatIdCountry('vat_id_country'),

  /// The checking service does not know the number.
  vatIdInvalid('vat_id_invalid'),

  /// The number was not checked, or the check is too old.
  vatCheck('vat_check'),

  /// The checking service gave no answer.
  vatCheckNoAnswer('vat_check_no_answer'),

  /// A deposit for goods that would be without VAT has no rule.
  deposit('deposit', refused: true),

  /// The goods leave from or go to a place with VAT rules of its own.
  territory('territory', refused: true),

  /// Goods that leave the Union are collected by the customer or its carrier.
  senderCustomer('sender_customer', refused: true),

  /// The customer in another member state is a private person.
  private('private', refused: true),

  /// The goods go to another country than the customer's.
  thirdCountry('third_country', refused: true),

  /// Only the app says this, of a document being written: the VAT is worked out when it is saved.
  afterSaving('app:after_saving'),

  /// A word this app does not know: it is shown as open and allows nothing.
  unknown('');

  const GoodsAbroadAnswer(this.word, {this.refused = false});

  /// The word the server writes.
  final String word;

  /// Whether nothing that somebody fills in changes the answer.
  final bool refused;

  /// Whether the line can be invoiced, with the home VAT or without.
  bool get invoiced => this == ok || this == freeUnion || this == freeExport;

  /// The answer behind [word].
  static GoodsAbroadAnswer of(String? word) => values.firstWhere((a) => a.word == word, orElse: () => unknown);
}

/// The way goods take: the country they leave [from], the one they go [to], and whether a person [said] that the home VAT is
/// right for it.
typedef GoodsWay = ({String from, String to, bool said});

/// The facts of a sale to a customer abroad, as the server's goods_sale_facts gives them, with the postal codes of both ends.
@immutable
class GoodsSaleFacts {
  const GoodsSaleFacts({
    required this.regime,
    required this.capacity,
    required this.vatId,
    required this.check,
    required this.sender,
    required this.fromPostal,
    required this.toPostal,
    this.deposit = false,
    this.on,
  });

  /// The same sale with its goods going to a place with the postal code [postal].
  GoodsSaleFacts goingTo(String postal) => GoodsSaleFacts(
    regime: regime, capacity: capacity, vatId: vatId, check: check, sender: sender,
    fromPostal: fromPostal, toPostal: postal, deposit: deposit, on: on, //
  );

  /// The VAT regime of the seller, and whether the customer is a business (business, consumer, or nobody said).
  final String regime, capacity;

  /// The customer's VAT number and the state of its check: valid, invalid, no_answer, old or none.
  final String vatId, check;

  /// Who sends the goods; null when nobody said it.
  final GoodsSender? sender;

  /// The postal codes of the place the goods leave from and of the one they go to.
  final String fromPostal, toPostal;

  /// Whether a deposit is asked.
  final bool deposit;

  /// The day it is asked for, as an ISO date; null for the rules in force.
  final String? on;
}

/// Whether goods of a seller in [seller] sent the way [kind] (union, export) have a rule in [taxes]: the country's own sentence.
bool _freeRule(TaxReferenceSet taxes, String seller, String kind, {String? on}) =>
    taxes.ownMentionFor('goods_$kind', taxes.euCode(seller, asOf: on), asOf: on) != null;

/// What a postal code says about a place: nothing special, no code to tell by, or a place whose VAT rules nobody read.
enum _Place { settled, asked, open }

/// What the postal code [postal] says of a place in [country]: the twin of goods_place_state.
_Place _placeState(TaxReferenceSet taxes, String country, String postal, String? on) {
  final home = taxes.euCode(country, asOf: on);
  final gate = taxes.ownRows(TaxDomain.issuingGate, home, asOf: on).where((r) => r.key == 'goods_territory').firstOrNull;
  if (gate == null) return _Place.settled;
  final codes = switch (gate.value) { final IssuingGateValue v => v.outsideVatPostalCodes, _ => const <String>[] };
  if (codes.isEmpty) return _Place.open;
  // people write the code with blanks, dashes and the country in front, and some countries have a second sign
  final second = const {'FI': 'AX', 'GR': 'EL', 'GB': 'UK'}[home];
  final written = postal.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  final code = second != null && written.startsWith(second) ? '$home${written.substring(second.length)}' : written;
  if (codes.every(RegExp(r'^[0-9]+$').hasMatch)) {
    if (!RegExp('^($home|${home[0]})?[0-9]{5}\$').hasMatch(code)) return _Place.asked;
    return codes.any(code.substring(code.length - 5).startsWith) ? _Place.open : _Place.settled;
  }
  // British codes can begin like a sign of one letter (E1, G1), so only the whole sign is taken off them
  final bare = code.startsWith(home) ? code.substring(home.length) : code;
  if (codes.any(bare.startsWith)) return _Place.open;
  return RegExp(r'^[A-Z]{1,2}[0-9][A-Z0-9]?[0-9][A-Z]{2}$').hasMatch(bare) ? _Place.settled : _Place.asked;
}

/// Whether a postal code has to be asked for a place in [country], because [postal] does not say which part of it is meant.
bool postalCodeAsked(TaxReferenceSet taxes, String country, String postal) =>
    _placeState(taxes, country, postal, null) == _Place.asked;

/// The postal code [postal] of a record whose town is [town] today, for the copy of it in a document that names the town [copied]:
/// only while both name the same one, without regard to case and blanks, or while the copy names none. The twin of
/// goods_copy_postal; null where the code has to be asked for.
String? postalCodeForCopy({required String copied, required String town, required String postal}) {
  String bare(String s) => s.replaceAll(RegExp(r'\s'), '').toLowerCase();
  return bare(copied).isEmpty || bare(copied) == bare(town) ? postal : null;
}

/// What keeps goods for a customer in [customer], sold from [seller], from being invoiced without VAT on the way [from] to
/// [to]: every fact that is missing, or the one reason why it is refused. Empty when they are free. The twin of the server's
/// goods_free_missing, which asks in the same order.
List<GoodsAbroadAnswer> goodsFreeMissing({
  required String customer,
  required String seller,
  required String from,
  required String to,
  required GoodsSaleFacts sale,
  required TaxReferenceSet taxes,
}) {
  final on = sale.on;
  String one(String code) => taxes.euCode(code, asOf: on);
  final goes = one(to);
  if (goes.isEmpty || !PostalGeography.countries.any((c) => c.code == goes)) return const [GoodsAbroadAnswer.deliveryCountry];
  if (sale.deposit) return const [GoodsAbroadAnswer.deposit];
  final leaves = _placeState(taxes, from, sale.fromPostal, on), place = _placeState(taxes, to, sale.toPostal, on);
  if (leaves == _Place.open || place == _Place.open) return const [GoodsAbroadAnswer.territory];
  final missing = [
    if (sale.sender == null) GoodsAbroadAnswer.sender,
    if (leaves == _Place.asked) GoodsAbroadAnswer.fromPostalCode,
    if (place == _Place.asked) GoodsAbroadAnswer.postalCode,
  ];
  if (!taxes.isEu(goes, asOf: on)) {
    return const {GoodsSender.customer, GoodsSender.carrierCustomer}.contains(sale.sender)
        ? const [GoodsAbroadAnswer.senderCustomer]
        : missing;
  }
  if (sale.capacity == 'consumer') return const [GoodsAbroadAnswer.private];
  // goods that end in a third country may be a chain of three businesses, and nothing here can tell
  if (one(customer) != goes) return const [GoodsAbroadAnswer.thirdCountry];
  final number = sale.vatId.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  final of = RegExp('^[A-Z]{2}').hasMatch(number) ? one(number.substring(0, 2)) : '';
  return [
    ...missing,
    if (sale.capacity != 'business') GoodsAbroadAnswer.buyerCapacity,
    if (sale.vatId.isEmpty)
      GoodsAbroadAnswer.buyerVatId
    else if (of == one(seller))
      GoodsAbroadAnswer.vatIdHome
    else if (!taxes.isEu(of, asOf: on))
      GoodsAbroadAnswer.vatIdCountry
    else
      ...switch (sale.check) {
        'valid' => const [],
        'invalid' => const [GoodsAbroadAnswer.vatIdInvalid],
        'no_answer' => const [GoodsAbroadAnswer.vatCheckNoAnswer],
        _ => const [GoodsAbroadAnswer.vatCheck],
      },
  ];
}

/// Whether goods for a customer abroad have no rule at all, before any fact of the sale is asked: the seller charges no VAT,
/// the goods do not leave from its country, or no rule was read for it. The customer is taxed as any other.
bool _noRule({
  required String regime,
  required String seller,
  required GoodsWay way,
  required TaxReferenceSet taxes,
  String? on,
}) =>
    regime != 'vat_registered' ||
    way.from != seller ||
    !_freeRule(taxes, seller, way.to.isEmpty || taxes.isEu(way.to, asOf: on) ? 'union' : 'export', on: on);

/// What the rules for a customer abroad are asked with: the tax reference, the VAT regime of the seller and the facts of the
/// sale. A document being written knows no facts of the sale: the server reads them when it is saved.
typedef GoodsAbroadRules = ({TaxReferenceSet taxes, String regime, GoodsSaleFacts? sale});

/// The answer for goods from [seller] that go the [way] to a customer in [buyer], another country, by the [rules]; every code is
/// the one code of its country. Null where the goods stay in the seller's country: the home VAT is then asked about.
GoodsAbroadAnswer? _answerAbroad(String buyer, String seller, GoodsWay way, GoodsAbroadRules rules) {
  final (:taxes, :regime, :sale) = rules;
  if (_noRule(regime: regime, seller: seller, way: way, taxes: taxes, on: sale?.on)) return GoodsAbroadAnswer.customerAbroad;
  if (way.to == seller) {
    // a private customer of another member state has a rule of its own, wherever the goods go inside the Union
    return sale?.capacity == 'consumer' && taxes.isEu(buyer, asOf: sale?.on) ? GoodsAbroadAnswer.customerAbroad : null;
  }
  if (sale == null) return way.to.isEmpty ? GoodsAbroadAnswer.deliveryCountry : GoodsAbroadAnswer.afterSaving;
  return goodsFreeMissing(customer: buyer, seller: seller, from: way.from, to: way.to, sale: sale, taxes: taxes).firstOrNull ??
      (taxes.isEu(way.to, asOf: sale.on) ? GoodsAbroadAnswer.freeUnion : GoodsAbroadAnswer.freeExport);
}

/// What can be said of goods for a customer in [customer] with the VAT [treatment], sold from [seller], that go the [way].
/// [codeOf] gives the one code of a country that has two. For a customer abroad the [abroad] rules are asked; without them such
/// a customer has none. Without the facts of the sale the answer is, where a rule can hold, that it is worked out when the
/// document is saved.
GoodsAbroadAnswer goodsAbroadAnswer({
  required String customer,
  required String treatment,
  required String seller,
  required GoodsWay way,
  required String Function(String code) codeOf,
  GoodsAbroadRules? abroad,
}) {
  String one(String code) => codeOf(code.trim().toUpperCase());
  final home = one(seller), buyer = one(customer), to = one(way.to), from = one(way.from);
  if (buyer.isEmpty) return GoodsAbroadAnswer.customerCountry;
  if (!const {'auto', 'domestic'}.contains(treatment)) return GoodsAbroadAnswer.customerAbroad;
  if (buyer != home) {
    if (abroad == null || treatment == 'domestic') return GoodsAbroadAnswer.customerAbroad;
    final answer = _answerAbroad(buyer, home, (from: from, to: to, said: way.said), abroad);
    if (answer != null) return answer;
  }
  if (to.isEmpty) return GoodsAbroadAnswer.deliveryCountry;
  if (way.said || (buyer == home && from == home && to == home)) return GoodsAbroadAnswer.ok;
  return GoodsAbroadAnswer.homeVat;
}
