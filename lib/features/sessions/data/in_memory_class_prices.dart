// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The prices of the classes in memory, for the Demo and the tests: the classes of a booking port, each priced by a rule.
import '../domain/class_price.dart';
import '../domain/session_booking.dart';

/// The [ClassPricePort] over the classes of [_book].
class InMemoryClassPrices implements ClassPricePort {
  /// [_priceOf] answers what a class costs its reader, null for a free one.
  const InMemoryClassPrices(this._book, this._priceOf);

  final SessionBookingPort _book;
  final Future<ClassPrice?> Function(
    String workspaceId,
    BookableSession session,
  )
  _priceOf;

  @override
  Future<Map<String, ClassPrice>> prices(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async => {
    for (final s in await _book.upcoming(workspaceId, from: from, to: to))
      // an appointment is priced on its own page, as the server leaves it out
      if (!s.appointment)
        // a class that costs its reader nothing has no entry
        s.id: ?await _priceOf(workspaceId, s),
  };
}
