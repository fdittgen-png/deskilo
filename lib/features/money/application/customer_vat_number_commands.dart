// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does to the VAT numbers a customer has in other countries: add one, remove one, have one checked.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/customer_vat_number.dart';
import 'check_vies.dart';

/// The commands of the further VAT numbers. The caller words what the server refused.
class CustomerVatNumberCommands {
  const CustomerVatNumberCommands(this._repository, this._check);

  final CustomerVatNumberRepository _repository;
  final CheckVies _check;

  /// Keeps [vatId] as the number the customer [subjectId] has in the country it names.
  Future<CommandOutcome<void>> save(String workspaceId, String subjectId, String vatId) => runCommand(
    () async => _repository.save(workspaceId, subjectId, vatId.trim()),
    what: 'saving a VAT number of a customer',
  );

  /// Removes the further number [numberId] of the customer [subjectId].
  Future<void> remove(String workspaceId, String subjectId, String numberId) =>
      _repository.remove(workspaceId, subjectId, numberId);

  /// Has [vatId] checked, whichever number of the customer [subjectId] it is: a document names the number, not its row.
  Future<void> check(String workspaceId, String subjectId, String vatId) async {
    final kept = await _repository.numbers(workspaceId, subjectId);
    await _check(workspaceId, subjectId, numberId: kept.idOf(vatId));
  }
}
