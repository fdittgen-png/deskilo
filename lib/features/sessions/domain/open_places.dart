// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The class places nobody paid for yet, of the whole business (`session_open_places_v1`): how many and for how much, by
// currency. The server decides each place by the rule its roster shows, past days included; nothing here adds up or
// guesses one.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// The open places of a business in one currency.
@immutable
class OpenPlaces {
  const OpenPlaces({
    required this.currency,
    required this.places,
    required this.openMinor,
    required this.oldestSessionId,
    required this.oldestStartsAt,
  });

  /// One row of the server's answer; one without its number or its amount throws, so it is never read as 0.
  factory OpenPlaces.fromRow(Object? row) {
    final r = JsonReader.of(row, context: 'session_open_places_v1');
    return OpenPlaces(
      currency: r.string('currency'),
      places: r.integer('places'),
      openMinor: r.integer('open_minor'),
      oldestSessionId: r.string('oldest_session_id'),
      oldestStartsAt: r.dateTime('oldest_starts_at'),
    );
  }

  final String currency;

  /// How many places are open.
  final int places;

  /// What they owe together, in minor units of [currency], VAT inside.
  final int openMinor;

  /// The earliest class that has one, whose roster settles it.
  final String oldestSessionId;

  /// When that class starts, or started.
  final DateTime oldestStartsAt;
}

/// Where the open places of a business are read.
abstract interface class OpenPlacesPort {
  /// The open places of [workspaceId], one row for each currency they are priced in; none when nothing is open. Refused
  /// to whoever does not manage the billing.
  Future<List<OpenPlaces>> open(String workspaceId);
}
