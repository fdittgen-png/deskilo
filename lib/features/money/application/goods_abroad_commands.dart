// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person supplies about goods that cross a border: that the home VAT is right for a way, and a country that is missing.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/goods_abroad.dart';

/// The two answers about the goods of a document. Each says whether the server took it, and with which refusal it did not.
class GoodsAbroadCommands {
  const GoodsAbroadCommands(this._repository);

  final GoodsAbroadRepository _repository;

  /// Records that the home VAT is right for the goods of [document] that go the way [from] to [to].
  Future<CommandOutcome<void>> sayHomeVat(
    GoodsDocument document, {
    required String from,
    required String to,
    required GoodsSender? sender,
    required String reason,
  }) => runCommand(
    () => _repository.sayHomeVat(document, from: from, to: to, sender: sender, reason: reason),
    what: 'home VAT of goods abroad not recorded',
  );

  /// Gives the customer of [document] the [country] its record lacks, or its saved address [addressId].
  Future<CommandOutcome<void>> giveCountry(GoodsDocument document, String country, {String? addressId}) => runCommand(
    () => _repository.giveCountry(document, country, addressId: addressId),
    what: 'missing country not saved',
  );
}
