// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a rental is charged, as the form that rents a place out shows it before the tap: the server's quote of each place
// rented (one, or every floor of a site) with the VAT the business charges on that day inside.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show vatSplit;
import 'package:meta/meta.dart';

import 'space_rental.dart';

/// What a price is asked for: the places rented together, the time in the business's own [timezone], and the unit the
/// length was chosen in (none: until a time).
@immutable
class RentalPriceAsk {
  const RentalPriceAsk({
    required this.workspaceId,
    required this.timezone,
    required this.places,
    required this.from,
    required this.to,
    this.unit,
  });

  final String workspaceId;
  final String timezone;
  final List<RentalPlace> places;
  final DateTime from;
  final DateTime to;
  final PriceUnit? unit;

  /// The question for one of the places, as the server's quote takes it.
  ({String workspaceId, RentalPlace place, DateTime from, DateTime to, PriceUnit? unit}) quoteOf(RentalPlace place) =>
      (workspaceId: workspaceId, place: place, from: from, to: to, unit: unit);

  @override
  bool operator ==(Object other) =>
      other is RentalPriceAsk &&
      other.workspaceId == workspaceId &&
      other.timezone == timezone &&
      other.places.length == places.length &&
      places.indexed.every((e) => other.places[e.$1] == e.$2) &&
      other.from == from &&
      other.to == to &&
      other.unit == unit;

  @override
  int get hashCode => Object.hash(workspaceId, timezone, Object.hashAll(places), from, to, unit);
}

/// The quotes of the places rented, each with its place, and the VAT rate they are booked with.
@immutable
class RentalPrice {
  const RentalPrice({required this.quotes, required this.vatPercent});

  /// Null for a place that has no price for this length.
  final List<({RentalPlace place, RentalQuote? quote})> quotes;

  /// The VAT inside the amounts, in percent; zero for a business that charges none.
  final double vatPercent;

  /// The places without a price for this length; the rental waits for them.
  List<RentalPlace> get unpriced => [
    for (final q in quotes)
      if (q.quote == null) q.place,
  ];

  /// What the customer is charged, VAT inside.
  int get amountMinor => quotes.fold(0, (sum, q) => sum + (q.quote?.amountMinor ?? 0));

  /// The amount without its VAT, split place by place as each is booked.
  int get netMinor => quotes.fold(0, (sum, q) => sum + vatSplit(q.quote?.amountMinor ?? 0, vatPercent).netCents);
}
