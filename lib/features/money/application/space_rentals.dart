// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the one door for pricing and renting out a place: the server decides (who may, the customer, the
// price, the place's other bookings); the answer is a closed outcome the screen words. A rental is never retried here:
// a lost answer is [CommandUnreached], and the screen retries with the SAME request id, which the server answers once.
import '../../../core/backend/sent_requests.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/space_rental.dart';

class SpaceRentals {
  const SpaceRentals(this._repository);

  final SpaceRentalRepository _repository;

  /// Replaces one place's rate card: its lines, and whether it takes its parent's prices while it has none; of a studio
  /// room the one for everyone, or for [practitionerId].
  Future<CommandOutcome<void>> setRateCard(
    String workspaceId,
    RentalPlace place,
    List<PriceRuleLine> lines, {
    required bool fallback,
    String? practitionerId,
  }) => runCommand(() async {
    await _repository.setLines(workspaceId, place, lines, practitionerId: practitionerId);
    if (!place.kind.hasParent) return;
    // the lines are saved by now
    await afterFirstWrite(() => _repository.setFallback(workspaceId, place, on: fallback));
  }, what: 'the rental prices were not answered');

  /// Rents one place to a billing customer.
  Future<CommandOutcome<SpaceRented>> rent(String workspaceId, SpaceRentalAsk ask) =>
      runCommand(() => _repository.rent(workspaceId, ask), what: 'a rental was not answered');

  /// Rents a place to [customerId] on every free date of [ask]. A lost answer is asked again with the same [requestId].
  Future<CommandOutcome<RentalSeriesBooked>> rentSeries(
    RentalSeriesAsk ask, {
    required String requestId,
    required String customerId,
  }) => runCommand(
    () => (_repository as RentalSeriesRepository).rentSeries(ask, requestId: requestId, customerId: customerId),
    what: 'a repeated rental was not answered',
  );

  /// Rents a whole site, every floor in one booking, and answers the reservations; asked only of a server that books whole
  /// sites.
  Future<CommandOutcome<List<String>>> rentSite(SiteRental ask) => runCommand(
    () => (_repository as SiteRentalRepository).rentSite(ask),
    what: 'the site rental was not answered',
  );
}
