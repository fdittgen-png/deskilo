// SPDX-License-Identifier: AGPL-3.0-or-later
//
// That a booking was just made in this window, and which: for a page of the app that has more to do with exactly that
// booking. It stays in this window, so another window or another person is never taken for it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One booking that was made just now, or with no [id] a repeat of several.
class BookingMade {
  const BookingMade(this.id);

  final String? id;
}

/// Tells of each booking the person makes in this window, once the server has answered with it.
class BookingsMade extends Notifier<BookingMade?> {
  @override
  BookingMade? build() => null;

  /// Says that the booking [id] was made; null for a repeat of several.
  void tell(String? id) => state = BookingMade(id);
}

/// The last booking made in this window; null before the first.
final bookingsMadeProvider = NotifierProvider<BookingsMade, BookingMade?>(BookingsMade.new);
