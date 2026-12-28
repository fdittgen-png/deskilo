// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery term of a quote or an order: a code and its place, such as "DAP Lyon". It says how far the business carries
// the goods, so it proposes who sends them; it says nothing about the VAT. The app's twin of the server's delivery_terms.
import 'package:meta/meta.dart';

import 'goods_sender.dart';

/// The delivery terms a document can name, each with who sends the goods by it.
enum DeliveryTermCode {
  exw('EXW', {GoodsSender.customer}),
  fca('FCA', {GoodsSender.carrierCustomer}),
  fas('FAS', {GoodsSender.carrierCustomer}),
  fob('FOB', {GoodsSender.carrierCustomer}),
  cpt('CPT', _sentByBusiness),
  cip('CIP', _sentByBusiness),
  dap('DAP', _sentByBusiness),
  dpu('DPU', _sentByBusiness),
  ddp('DDP', _sentByBusiness),
  cfr('CFR', _sentByBusiness),
  cif('CIF', _sentByBusiness);

  const DeliveryTermCode(this.wire, this.senders);

  /// The business sends the goods itself or orders a carrier: the term leaves open which.
  static const _sentByBusiness = {GoodsSender.business, GoodsSender.carrierBusiness};

  /// The code as the server and the paper write it.
  final String wire;

  /// Who sends the goods by this term.
  final Set<GoodsSender> senders;

  /// The code the server calls [word]; null for one this app does not know.
  static DeliveryTermCode? of(String word) => values.where((c) => c.wire == word).firstOrNull;
}

/// A delivery term as a document holds it: its code and its place, each as it was entered.
@immutable
class DeliveryTerm {
  const DeliveryTerm({required this.code, required this.place});

  /// The term in [raw], as the server writes it; null when the document names none.
  static DeliveryTerm? of(Object? raw) => switch (raw) {
    {'code': final String code, 'place': final String place} => DeliveryTerm(code: code, place: place),
    _ => null,
  };

  /// The most characters a place has.
  static const placeLimit = 80;

  /// The code, also one this app does not know, and the place it names.
  final String code, place;

  /// What the page and the paper say: the code and the place, such as "DAP Lyon".
  String get text => '$code $place';

  /// The sender the term names; null when it leaves two of them open, or when this app does not know the code.
  GoodsSender? get sender => switch (DeliveryTermCode.of(code)?.senders) {
    final open? when open.length == 1 => open.single,
    _ => null,
  };

  /// The part the server would refuse, by the name it gives it; null when the term can be saved.
  String? get refused => DeliveryTermCode.of(code) == null
      ? codeFact
      : place.trim().isEmpty || place.trim().length > placeLimit || place.contains(RegExp(r'[\x00-\x1f\x7f]'))
      ? placeFact
      : null;

  /// The names the server gives the two parts when it refuses one.
  static const codeFact = 'delivery_term_code', placeFact = 'delivery_term_place';

  /// Every name by which the server refuses a term: the whole of it, its code or its place.
  static const facts = {'delivery_term', codeFact, placeFact};

  /// The term as a save sends it and as the server keeps it, without blanks around the place.
  Map<String, Object?> toWire() => {'code': code, 'place': place.trim()};

  @override
  bool operator ==(Object other) => other is DeliveryTerm && other.code == code && other.place == place;

  @override
  int get hashCode => Object.hash(code, place);
}
