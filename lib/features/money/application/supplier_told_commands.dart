// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/ids/request_id.dart';
import '../domain/supplier_told.dart';

/// What a person does about what suppliers are told: sets it at a link, and refuses an invoice knowing it.
class SupplierToldCommands {
  /// Through [_repository].
  const SupplierToldCommands(this._repository);

  final SupplierToldRepository _repository;

  /// Switches [on] or off that the supplier of [linkId] is told.
  Future<CommandOutcome<void>> setTold(String workspaceId, String linkId, {required bool on}) =>
      runCommand(() => _repository.setTold(workspaceId, linkId, newRequestId(), on: on), what: 'what a supplier is told not saved');

  /// Refuses the inbox entry [documentId] for [reason], [supplierReads] being what the person was told.
  Future<InboxRefusal> refuse(String documentId, String reason, {required bool supplierReads}) async {
    final why = reason.trim();
    if (why.isEmpty) return InboxRefusal.needsReason;
    final done = await _repository.refuse(documentId, why, supplierReads: supplierReads);
    return done ? InboxRefusal.done : InboxRefusal.changed;
  }
}
