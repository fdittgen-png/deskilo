// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4532 -- what an owner does to the accounting export profiles of a business: keep one for an issuer, change its numbers, retire
// one, bring it back. The server decides; what it refused is told by a reason, never by its sentence.
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../domain/accounting_export_profile.dart';

/// Why a change of a profile was not made.
enum AccountingExportProfileProblem {
  /// The consultant number is 1 to 7 digits.
  consultantNumber,

  /// The client number is 1 to 5 digits.
  clientNumber,

  /// The account length is 4 to 8.
  accountLength,

  /// The first debtor or creditor account is a number.
  accountBase,

  /// The cost centre is at most 40 characters.
  costCentre,

  /// The issuer already has a profile for this format.
  taken,

  /// Anything else: no right, no connection, a profile that is not the business's.
  failed,
}

// the reasons the server names in the detail of its refusal (DKX05, 1027)
const _reasons = {
  'consultant_number': AccountingExportProfileProblem.consultantNumber,
  'client_number': AccountingExportProfileProblem.clientNumber,
  'account_length': AccountingExportProfileProblem.accountLength,
  'debtor_base': AccountingExportProfileProblem.accountBase,
  'creditor_base': AccountingExportProfileProblem.accountBase,
  'cost_centre': AccountingExportProfileProblem.costCentre,
  'profile_taken': AccountingExportProfileProblem.taken,
};

class AccountingExportProfileCommands {
  const AccountingExportProfileCommands(this._repository);

  final AccountingExportProfileRepository _repository;

  /// Every profile of [workspaceId], active and retired.
  Future<List<AccountingExportProfile>> profiles(String workspaceId) => _repository.profiles(workspaceId);

  /// A new profile for the issuer [siteId] (none = the business as a whole), or the new settings of [id].
  Future<AccountingExportProfileProblem?> save(
    String workspaceId, {
    String? id,
    String? siteId,
    required DatevProfileSettings settings,
  }) => _do('save accounting export profile failed', () async {
    await _repository.save(workspaceId, id: id, siteId: siteId, settings: settings, requestId: newRequestId());
  });

  /// Retires [id], or brings it back.
  Future<AccountingExportProfileProblem?> setRetired(String workspaceId, String id, {required bool retired}) =>
      _do('retire accounting export profile failed', () async {
        await _repository.setRetired(workspaceId, id, retired: retired, requestId: newRequestId());
      });

  Future<AccountingExportProfileProblem?> _do(String message, Future<void> Function() action) async {
    final problem = await guardSave(
      domain: 'money',
      message: message,
      action: action,
      problem: (e) => (_reasons[serverErrorDetails(e)] ?? AccountingExportProfileProblem.failed).name,
    );
    return problem == null ? null : AccountingExportProfileProblem.values.byName(problem);
  }
}
