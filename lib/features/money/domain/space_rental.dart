// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 5 -- renting out a space: an office or a level of the business is rented to a billing customer as a
// booking of that place for the customer, priced by the place's own rental fees (per hour, half day or day; the server
// charges the cheapest total for the time) and charged to the customer's ledger.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'room_rental.dart' show RoomFeeUnit;

export 'room_rental.dart' show RoomFeeUnit;

/// One rental price of one place: an office or a level.
class SpaceRentalFee {
  const SpaceRentalFee({this.officeId, this.levelId, required this.unit, required this.feeCents});

  factory SpaceRentalFee.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'space rental fee');
    return SpaceRentalFee(
      officeId: r.stringOrNull('office_id'),
      levelId: r.stringOrNull('level_id'),
      unit: RoomFeeUnit.of(r.string('unit')),
      feeCents: r.integer('fee_cents'),
    );
  }

  final String? officeId;
  final String? levelId;
  final RoomFeeUnit unit;
  final int feeCents;

  /// Whether this price is [placeId]'s, an office's or a level's.
  bool of(String placeId) => officeId == placeId || levelId == placeId;
}

/// A rental booked: its booking and the price charged to the customer.
typedef SpaceRented = ({String reservationId, int amountCents});

/// One rental asked for: once per [requestId], one office or one level for [customerId] from [startsAt] to [endsAt].
typedef SpaceRentalAsk = ({
  String requestId,
  String customerId,
  String? officeId,
  String? levelId,
  DateTime startsAt,
  DateTime endsAt,
});

/// Where rental prices are read and set, and places rented out.
abstract interface class SpaceRentalRepository {
  /// Every rental price of [workspaceId]'s offices and levels.
  Future<List<SpaceRentalFee>> fees(String workspaceId);

  /// Replaces the prices of one office or one level.
  Future<void> setFees(
    String workspaceId, {
    String? officeId,
    String? levelId,
    required List<({RoomFeeUnit unit, int feeCents})> fees,
  });

  /// Rents one office or level as [ask] says.
  Future<SpaceRented> rent(String workspaceId, SpaceRentalAsk ask);
}
