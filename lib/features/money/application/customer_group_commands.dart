// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person who manages the billing customers does to the customer groups:
// make or edit one, archive it or take it back, and put a customer in one. The
// server decides; what it refused is told by one of a few reasons, read from
// the code of its refusal, never from its sentence.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../domain/customer_group.dart';

/// The commands and reads of the customer groups. Each command answers null when it was done, else why it was not.
class CustomerGroupCommands {
  const CustomerGroupCommands(this._repository);

  final CustomerGroupRepository _repository;

  /// The groups an editor of a customer offers. When they cannot be read the failure is answered with them, so the
  /// editor says it and asks again; the customer is still edited and its group is left as it is.
  Future<OfferedCustomerGroups> offered(String workspaceId) => guardRead(
    domain: 'money',
    message: 'customer groups for the editor',
    read: () async => (groups: await _repository.groups(workspaceId), failure: null),
    fallback: (error) => (groups: const [], failure: error),
  );

  /// Makes a group, or edits [existing] at the revision it was read. The rules are checked first; nothing is sent for a
  /// code or a name that breaks one. [requestId] stays the same while the same content is sent again. [onSaved]
  /// takes the group as it was saved.
  Future<CustomerGroupProblem?> save(
    String workspaceId, {
    CustomerGroup? existing,
    required String code,
    required String name,
    String? requestId,
    void Function(CustomerGroup saved)? onSaved,
  }) async {
    final broken = validateCustomerGroup(code: code, name: name).values;
    if (broken.isNotEmpty) return broken.first;
    return _do('save customer group failed', () async {
      final saved = await _repository.save(
        workspaceId,
        existing: existing,
        code: code,
        name: name,
        requestId: requestId ?? newRequestId(),
      );
      onSaved?.call(saved);
    });
  }

  /// Archives [group], or takes it back.
  Future<CustomerGroupProblem?> setArchived(String workspaceId, CustomerGroup group, {required bool archived}) => _do(
    'archive customer group failed',
    () => _repository.setArchived(workspaceId, group, archived: archived, requestId: newRequestId()),
  );

  /// Puts the customer [subjectId] in the group [groupId], or in none (null).
  Future<CustomerGroupProblem?> give(String workspaceId, String subjectId, String? groupId) =>
      _do('set customer group failed', () => _repository.give(workspaceId, subjectId, groupId));

  /// Runs [action]; null when it was done, else the problem its refusal names.
  Future<CustomerGroupProblem?> _do(String message, Future<void> Function() action) async {
    final problem = await guardSave(
      domain: 'money',
      message: message,
      action: action,
      problem: (e) => _problemOf(serverErrorCode(e), serverErrorDetails(e)).name,
    );
    return problem == null ? null : CustomerGroupProblem.values.byName(problem);
  }

  /// The problem the refusal [code] with its [detail] says.
  static CustomerGroupProblem _problemOf(String? code, Object? detail) => switch ((code, detail)) {
    (DkCode.dku10, 'code') => CustomerGroupProblem.codeInvalid,
    (DkCode.dku10, 'name') => CustomerGroupProblem.nameInvalid,
    (DkCode.dku11, _) => CustomerGroupProblem.codeTaken,
    (DkCode.dku12, _) => CustomerGroupProblem.unknown,
    (DkCode.dku13, _) => CustomerGroupProblem.archived,
    (DkCode.dku05, _) => CustomerGroupProblem.stale,
    (DkCode.dkn01 || DkCode.dku02, _) => CustomerGroupProblem.notAllowed,
    _ => CustomerGroupProblem.failed,
  };
}
