// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4534 -- what an owner does to the privacy records of a business: keep a retention policy or a data store, change its words,
// retire one, bring it back. The server decides; what it refused is told by a reason, never by its sentence.
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../domain/privacy_records.dart';

class PrivacyRecordCommands {
  const PrivacyRecordCommands(this._repository);

  final PrivacyRecordRepository _repository;

  /// A new policy ([id] null) or the new words of [id]; an empty [periodText] names no period.
  Future<PrivacyRecordProblem?> savePolicy(
    String workspaceId, {
    String? id,
    required String name,
    required String periodText,
    required String basis,
  }) async =>
      retentionPolicyProblem(name, periodText, basis) ??
      await _do('save retention policy failed', () async {
        await _repository.savePolicy(
          workspaceId,
          id: id,
          name: name.trim(),
          periodMonths: int.tryParse(periodText.trim()),
          basis: basis.trim(),
          requestId: newRequestId(),
        );
      });

  /// A new store ([id] null) or the new words and policy of [id].
  Future<PrivacyRecordProblem?> saveStore(
    String workspaceId, {
    String? id,
    required String name,
    required String purpose,
    required String? policyId,
  }) async =>
      dataStoreProblem(name, purpose) ??
      await _do('save data store failed', () async {
        await _repository.saveStore(
          workspaceId,
          id: id,
          name: name.trim(),
          purpose: purpose.trim(),
          policyId: policyId,
          requestId: newRequestId(),
        );
      });

  /// Retires the policy [id], or brings it back.
  Future<PrivacyRecordProblem?> setPolicyRetired(String workspaceId, String id, {required bool retired}) =>
      _do('retire retention policy failed', () async {
        await _repository.setPolicyRetired(workspaceId, id, retired: retired, requestId: newRequestId());
      });

  /// Retires the store [id], or brings it back.
  Future<PrivacyRecordProblem?> setStoreRetired(String workspaceId, String id, {required bool retired}) =>
      _do('retire data store failed', () async {
        await _repository.setStoreRetired(workspaceId, id, retired: retired, requestId: newRequestId());
      });

  Future<PrivacyRecordProblem?> _do(String message, Future<void> Function() action) async {
    final problem = await guardSave(
      domain: 'profile',
      message: message,
      action: action,
      // the server names the reason in the detail of its refusal (DKX06): name, period, text or policy
      problem: (e) => PrivacyRecordProblem.values.asNameMap()[serverErrorDetails(e)]?.name ?? PrivacyRecordProblem.failed.name,
    );
    return problem == null ? null : PrivacyRecordProblem.values.byName(problem);
  }
}
