// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one door for placing and releasing a hold on client records and for putting a record under a policy. A sheet keeps
// one [ClientRecordAttempt]: the same content sent again after a lost answer is the same request, which acts once.
import '../../../core/failure/app_failure.dart';
import '../domain/client_record_holds.dart';
import 'client_record_commands.dart';

/// Sends what whoever administers the client records decides about keeping them.
class ClientRecordHoldCommands {
  const ClientRecordHoldCommands(this._repository);

  final ClientRecordHoldsRepository _repository;

  /// Why [outcome] was refused; null when it was not refused.
  static HoldRefusal? refusalOf(CommandOutcome<Object?> outcome) => switch (outcome) {
    CommandRefused(:final refusal) => HoldRefusal.of(refusal.code, refusal.details),
    _ => null,
  };

  /// Places a hold on the record [recordId], or on the whole business without one, with the [reason].
  Future<CommandOutcome<void>> place(
    String workspaceId, {
    required String? recordId,
    required String reason,
    required ClientRecordAttempt attempt,
  }) => attempt.send(
    ['hold', recordId, reason.trim()],
    (requestId) => _repository.place(workspaceId, recordId: recordId, reason: reason.trim(), requestId: requestId),
    what: 'hold on client records not placed',
  );

  /// Releases the hold [holdId] with the [reason].
  Future<CommandOutcome<void>> release(
    String workspaceId,
    String holdId, {
    required String reason,
    required ClientRecordAttempt attempt,
  }) => attempt.send(
    ['release', holdId, reason.trim()],
    (requestId) => _repository.release(workspaceId, holdId, reason: reason.trim(), requestId: requestId),
    what: 'hold on client records not released',
  );

  /// Puts the record [recordId], read at [revision], under the policy [policyId].
  Future<CommandOutcome<void>> namePolicy(
    String workspaceId,
    String recordId, {
    required int revision,
    required String policyId,
    required ClientRecordAttempt attempt,
  }) => attempt.send(
    ['policy', recordId, revision, policyId],
    (requestId) =>
        _repository.namePolicy(workspaceId, recordId, revision: revision, policyId: policyId, requestId: requestId),
    what: 'policy of a client record not named',
  );
}
