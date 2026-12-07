// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the Demo's rental prices and rentals: held in memory, the price the cheapest total of the place's prices
// for the time (hours rounded up, half days of four hours capped at two a day, days touched), as the server reckons it
// for a business without a booking granularity of its own. A booking for the rental is made through [book] when the
// Demo wires one, so the place reads as taken.
import '../../../features/money/domain/space_rental.dart';

class FakeSpaceRentalRepository implements SpaceRentalRepository {
  FakeSpaceRentalRepository({this.book});

  /// Books the rented place for the customer; the Demo's reservations, when wired.
  final Future<String> Function({
    required String workspaceId,
    required String customerId,
    String? officeId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
  })?
  book;

  final prices = <({String workspaceId, SpaceRentalFee fee})>[];
  final rentals = <({String requestId, String customerId, String placeId, DateTime startsAt, int amountCents})>[];

  @override
  Future<List<SpaceRentalFee>> fees(String workspaceId) async => [
    for (final p in prices)
      if (p.workspaceId == workspaceId) p.fee,
  ];

  @override
  Future<void> setFees(
    String workspaceId, {
    String? officeId,
    String? levelId,
    required List<({RoomFeeUnit unit, int feeCents})> fees,
  }) async {
    final place = officeId ?? levelId!;
    prices.removeWhere((p) => p.workspaceId == workspaceId && p.fee.of(place));
    for (final f in fees) {
      prices.add((
        workspaceId: workspaceId,
        fee: SpaceRentalFee(officeId: officeId, levelId: levelId, unit: f.unit, feeCents: f.feeCents),
      ));
    }
  }

  @override
  Future<SpaceRented> rent(
    String workspaceId, {
    required String requestId,
    required String customerId,
    String? officeId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    final place = officeId ?? levelId!;
    for (final r in rentals) {
      if (r.requestId == requestId) return (reservationId: 'rental-$requestId', amountCents: r.amountCents);
    }
    final minutes = endsAt.difference(startsAt).inMinutes;
    final totals = [
      for (final p in prices)
        if (p.workspaceId == workspaceId && p.fee.of(place))
          p.fee.feeCents *
              switch (p.fee.unit) {
                RoomFeeUnit.hour => (minutes / 60).ceil(),
                RoomFeeUnit.halfDay => (minutes / 240).ceil().clamp(1, 2),
                RoomFeeUnit.day => 1,
              },
    ];
    if (totals.isEmpty) throw StateError('DKK38: the place has no rental price for this length');
    final amount = totals.reduce((a, b) => a < b ? a : b);
    final id =
        await book?.call(
          workspaceId: workspaceId,
          customerId: customerId,
          officeId: officeId,
          levelId: levelId,
          startsAt: startsAt,
          endsAt: endsAt,
        ) ??
        'rental-$requestId';
    rentals.add((requestId: requestId, customerId: customerId, placeId: place, startsAt: startsAt, amountCents: amount));
    return (reservationId: id, amountCents: amount);
  }
}
