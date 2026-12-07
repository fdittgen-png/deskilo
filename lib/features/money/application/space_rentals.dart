// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the one door for pricing and renting out a place: the server decides (who may, the customer, the price, the
// place's other bookings); the answer is a closed outcome the screen words. A rental is never retried here: a lost
// answer is [CommandUnreached], and the screen retries with the SAME request id, which the server answers once.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/space_rental.dart';

class SpaceRentals {
  const SpaceRentals(this._repository);

  final SpaceRentalRepository _repository;

  /// Replaces the prices of one office or one level.
  Future<CommandOutcome<void>> setFees(
    String workspaceId, {
    String? officeId,
    String? levelId,
    required List<({RoomFeeUnit unit, int feeCents})> fees,
  }) => runCommand(
    () => _repository.setFees(workspaceId, officeId: officeId, levelId: levelId, fees: fees),
    what: 'the rental prices were not answered',
  );

  /// Rents one office or level to a billing customer.
  Future<CommandOutcome<SpaceRented>> rent(
    String workspaceId, {
    required String requestId,
    required String customerId,
    String? officeId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) => runCommand(
    () => _repository.rent(
      workspaceId,
      requestId: requestId,
      customerId: customerId,
      officeId: officeId,
      levelId: levelId,
      startsAt: startsAt,
      endsAt: endsAt,
    ),
    what: 'a rental was not answered',
  );
}
