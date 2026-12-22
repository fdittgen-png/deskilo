// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a class costs the person who reads it (`session_class_prices_v1`): its price with the VAT inside, the rate that is
// inside it, and whether something the person holds would pay for it. The server answers all three; nothing here
// computes a price, a rate or a cover.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// The price of one class for one person. A free class has none: it is not in the answer.
@immutable
class ClassPrice {
  const ClassPrice({
    required this.sessionId,
    required this.priceMinor,
    required this.currency,
    this.vatCharged = false,
    this.vatPercent,
    this.covered = false,
  });

  /// One row of the server's answer; one without its price or its currency throws, so it is never read as 0.
  factory ClassPrice.fromRow(Object? row) {
    final r = JsonReader.of(row, context: 'session_class_prices_v1');
    return ClassPrice(
      sessionId: r.string('session_id'),
      priceMinor: r.integer('price_minor'),
      currency: r.string('currency'),
      vatCharged: r.boolOr('vat_charged', fallback: false),
      vatPercent: r.numOrNull('vat_percent'),
      covered: r.boolOr('covered', fallback: false),
    );
  }

  final String sessionId;

  /// What the class costs in minor units of [currency], VAT inside.
  final int priceMinor;
  final String currency;

  /// Whether the business charges VAT: only then is VAT said beside the price.
  final bool vatCharged;

  /// The rate of the class's service, in percent; null when the business charges no VAT or has no rate for it.
  final num? vatPercent;

  /// Whether something the person holds pays for this class, or paid their place in it.
  final bool covered;
}

/// Where the prices of the classes are read.
abstract interface class ClassPricePort {
  /// The priced classes of [workspaceId] starting from [from] up to [to], by session id, for the signed-in person. A
  /// free class is left out.
  Future<Map<String, ClassPrice>> prices(String workspaceId, {required DateTime from, required DateTime to});
}
