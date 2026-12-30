// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When a record of a business with a chosen date was really made. The server keeps it beside the date of the business.
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the server keeps the real moment of, beside the date of the business it is shown with.
enum MadeRecord { invoice, order, onlinePayment, booking }

/// The date and time at which a record was really made, on the clock of its business; null where nothing is to be said. The app installs
/// who asks the server.
final realMomentProvider = FutureProvider.autoDispose.family<DateTime?, ({String business, MadeRecord record, String id})>(
  (ref, of) => null,
  name: 'realMomentProvider',
);
