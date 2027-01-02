// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person decides about a credit note besides its quantities (its reason,
// where the goods go), and the figures the server answers before it is issued.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// The reasons the business chooses from; anything else is the person's own words.
enum CreditNoteReason {
  damaged('damaged'),
  wrongItem('wrong_item'),
  priceAgreedLater('price_agreed_later'),
  serviceNotProvided('service_not_provided'),
  serviceNotAsAgreed('service_not_as_agreed');

  const CreditNoteReason(this.wire);

  /// The code the credit note keeps.
  final String wire;

  /// Whether the reason fits an invoice that sells [goods], [services] or both.
  bool fits({required bool goods, required bool services}) => switch (this) {
    damaged || wrongItem => goods,
    serviceNotProvided || serviceNotAsAgreed => services,
    priceAgreedLater => true,
  };

  /// The reason [text] is the code of, or null for a person's own words.
  static CreditNoteReason? fromWire(String text) =>
      values.where((r) => r.wire == text).firstOrNull;
}

/// The longest reason a credit note takes.
const creditNoteReasonMax = 300;

/// Where the goods of a credit note go.
enum CreditGoodsTo { origin, place, customer }

/// Where the goods go; [placeId] names the place of [CreditGoodsTo.place].
@immutable
class CreditNoteGoods {
  const CreditNoteGoods(this.to, {this.placeId});

  final CreditGoodsTo to;
  final String? placeId;

  /// The choice as the server reads it.
  Map<String, String> toJson() => {
    'to': to.name,
    if (to == CreditGoodsTo.place) 'location_id': ?placeId,
  };

  @override
  bool operator ==(Object other) =>
      other is CreditNoteGoods && other.to == to && other.placeId == placeId;

  @override
  int get hashCode => Object.hash(to, placeId);
}

/// The figures of a credit note that is not issued yet, all of them the
/// server's: the app adds up nothing.
@immutable
class CreditNotePreview {
  const CreditNotePreview({
    required this.netCents,
    required this.vatCents,
    required this.totalCents,
    required this.currency,
    required this.stillDueCents,
    required this.refundDueCents,
    required this.hasGoods,
    required this.goodsPlaces,
  });

  /// Reads the answer of `preview_invoice_credit_note_v1`; a missing figure is an error, never 0.
  factory CreditNotePreview.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'preview_invoice_credit_note_v1');
    return CreditNotePreview(
      netCents: r.integer('net_cents'),
      vatCents: r.integer('vat_cents'),
      totalCents: r.integer('total_cents'),
      currency: r.string('currency'),
      stillDueCents: r.integer('still_due_cents'),
      refundDueCents: r.integer('refund_due_cents'),
      hasGoods: r.raw('has_goods') == true,
      goodsPlaces: [
        for (final p in r.raw('goods_places') as List? ?? const [])
          if (JsonReader.of(p, context: 'goods_places') case final place)
            (id: place.string('id'), name: place.string('name')),
      ],
    );
  }

  /// What the credit note takes off, above zero.
  final int netCents;
  final int vatCents;
  final int totalCents;
  final String currency;

  /// What the customer still has to pay on the invoice after it.
  final int stillDueCents;

  /// What the business has to pay back on it.
  final int refundDueCents;

  /// Whether goods that left the stock are credited.
  final bool hasGoods;

  /// The places those goods were sold from.
  final List<({String id, String name})> goodsPlaces;

  @override
  bool operator ==(Object other) =>
      other is CreditNotePreview &&
      other.netCents == netCents &&
      other.vatCents == vatCents &&
      other.totalCents == totalCents &&
      other.currency == currency &&
      other.stillDueCents == stillDueCents &&
      other.refundDueCents == refundDueCents &&
      other.hasGoods == hasGoods;

  @override
  int get hashCode => Object.hash(netCents, vatCents, totalCents, currency, stillDueCents, refundDueCents, hasGoods);
}
