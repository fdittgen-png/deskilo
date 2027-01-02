// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The notice that a member left the business, as the server writes it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// How many bookings were still ahead when the person of a `member_left` notice left. Those still to come now are counted anew
/// where they can be freed.
int bookingsAheadOnLeaving(Map<String, dynamic> payload) =>
    JsonReader(payload, context: 'member_left').intOrNull('bookings') ?? 0;
