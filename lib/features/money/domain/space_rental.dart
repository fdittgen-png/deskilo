// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- renting out a space: a level, an office, a table or a seat of the business is rented to a billing
// customer as a booking of that place for the customer. The place's rate card prices it: lines of a unit (hour, half
// day, day, week, month, year, or one flat price) for a band of counts. A place without lines takes its parent's only
// when the owner says so. The server quotes and charges (price_rule_quote); these are the shapes it answers with.
import 'price_units.dart';
import 'rental_series.dart';

export 'price_units.dart' show PriceUnit;
export 'rental_charges.dart';
export 'rental_series.dart';

/// What a rate card prices: the four kinds of place a rental applies to, and a room of the studio, hired by the
/// practitioners who reserve it for their own work.
enum RentalPlaceKind {
  level,
  office,
  desk,
  seat,
  sessionRoom('session_room');

  const RentalPlaceKind([this._wire]);

  final String? _wire;

  /// The kind as the server names it.
  String get wire => _wire ?? name;

  /// Whether a place of this kind may be told to take its parent's prices. A level has no parent; a room without prices
  /// always costs what the place it is does.
  bool get hasParent => this != level && this != sessionRoom;
}

/// One place of the business: its kind and its id.
typedef RentalPlace = ({RentalPlaceKind kind, String id});

/// How a line charges a count that falls in its band: per unit, or one price for the whole.
enum PriceLineMode {
  perUnit('per_unit'),
  flat('flat');

  const PriceLineMode(this.wire);

  final String wire;

  static PriceLineMode of(String? wire) => wire == flat.wire ? flat : perUnit;
}

/// The top of an open-ended band, for comparing bands.
const _open = 1 << 30;

/// One line of a place's rate card: a [unit], a band of counts [fromUnits]..[toUnits] (open-ended when null), and the
/// price charged to a count in it.
class PriceRuleLine {
  const PriceRuleLine({
    this.id,
    required this.place,
    this.practitionerId,
    required this.unit,
    this.fromUnits = 1,
    this.toUnits,
    this.mode = PriceLineMode.perUnit,
    required this.priceMinor,
  });

  /// The server's id; null for a line not saved yet.
  final String? id;
  final RentalPlace place;

  /// The one practitioner a studio room's line is for; null for everyone.
  final String? practitionerId;
  final PriceUnit unit;
  final int fromUnits;
  final int? toUnits;
  final PriceLineMode mode;
  final int priceMinor;

  /// Whether this line's band and [other]'s share a count of the same unit.
  bool overlaps(PriceRuleLine other) =>
      unit == other.unit && fromUnits <= (other.toUnits ?? _open) && other.fromUnits <= (toUnits ?? _open);
}

/// Why a rate card cannot be saved as it stands: the server refuses the same (DKK42 for bands that overlap).
enum RateCardProblem { band, price, overlap }

/// The first problem of [lines], or null: a band that starts below 1 or ends before it starts, a price that is not above
/// 0, two bands of one unit that overlap.
RateCardProblem? rateCardProblem(List<PriceRuleLine> lines) {
  for (final l in lines) {
    if (l.fromUnits < 1 || (l.toUnits != null && l.toUnits! < l.fromUnits)) return RateCardProblem.band;
    if (l.priceMinor <= 0) return RateCardProblem.price;
  }
  for (var i = 0; i < lines.length; i++) {
    for (var j = i + 1; j < lines.length; j++) {
      if (lines[i].overlaps(lines[j])) return RateCardProblem.overlap;
    }
  }
  return null;
}

/// What a rental of a place for a time costs, and by which line (of the place itself or, by its fallback, a parent's).
class RentalQuote {
  const RentalQuote({
    required this.lineId,
    required this.owner,
    required this.unit,
    required this.mode,
    required this.units,
    required this.unitPriceMinor,
    required this.amountMinor,
  });

  final String lineId;

  /// The place whose line applied: the rented place, or a parent it takes its prices from.
  final RentalPlace owner;
  final PriceUnit unit;
  final PriceLineMode mode;
  final int units;
  final int unitPriceMinor;
  final int amountMinor;
}

/// A rental booked: its booking, its end, and the price charged to the customer.
typedef SpaceRented = ({String reservationId, DateTime endsAt, int amountCents});

/// One rental asked for, once per [requestId]: [place] for [customerId] from [startsAt], either for a length of
/// [units] [unit]s or until [endsAt].
typedef SpaceRentalAsk = ({
  String requestId,
  String customerId,
  RentalPlace place,
  DateTime startsAt,
  DateTime? endsAt,
  PriceUnit? unit,
  int? units,
});

/// Where rate cards are read and set, quotes asked for, and places rented out.
abstract interface class SpaceRentalRepository {
  /// Every rate-card line of [workspaceId]'s places.
  Future<List<PriceRuleLine>> lines(String workspaceId);

  /// The ids of the places that take their parent's prices while they have none of their own.
  Future<Set<String>> fallbacks(String workspaceId);

  /// Replaces the lines of one place; of a studio room those for everyone, or those for [practitionerId] only.
  Future<void> setLines(String workspaceId, RentalPlace place, List<PriceRuleLine> lines, {String? practitionerId});

  /// Lets [place] take its parent's prices, or stops it.
  Future<void> setFallback(String workspaceId, RentalPlace place, {required bool on});

  /// The price of [place] from [from] to [to], in [unit] when a length was chosen in it; null when no line holds it.
  Future<RentalQuote?> quote(String workspaceId, RentalPlace place, DateTime from, DateTime to, {PriceUnit? unit});

  /// Rents a place as [ask] says.
  Future<SpaceRented> rent(String workspaceId, SpaceRentalAsk ask);
}

/// A place rented out every week or month in one request, and its dates before that.
abstract interface class RentalSeriesRepository {
  /// The dates [ask] falls on, each free or taken, with its amount; nothing is booked.
  Future<RentalSeriesDates> seriesDates(RentalSeriesAsk ask);

  /// Rents every free date of [ask] to [customerId], once per [requestId]; a refusal books none.
  Future<RentalSeriesBooked> rentSeries(RentalSeriesAsk ask, {required String requestId, required String customerId});
}

/// A site is booked in a single transaction, using the amounts displayed for every level.
typedef SiteRental = ({
  String workspaceId, String requestId, String customerId, String siteId,
  DateTime from, DateTime to, Map<String, int> prices,
});

abstract interface class SiteRentalRepository {
  /// Rents every floor of the site as [ask] says; answers the reservations made, one for each floor.
  Future<List<String>> rentSite(SiteRental ask);
}
