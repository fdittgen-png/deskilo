// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- what an owner does to the VAT filing profiles of a business: keep the facts of a country from a day, retire a row, bring it
// back. The server decides; what it refused is told by a reason, never by its sentence.
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../domain/vat_filing_profile.dart';

/// Why a change of a filing profile was not made.
enum VatFilingProfileProblem {
  /// A country, the day and facts within their lengths are needed.
  malformed,

  /// A fact the country does not file, or a malformed Italian fiscal code.
  facts,

  /// The country already has an active row from that day.
  taken,

  /// Anything else: no right, no connection, a row that is not the business's.
  failed,
}

// the reasons the server names in the detail of its refusal (DKV03, 1038)
const _reasons = {
  'profile_malformed': VatFilingProfileProblem.malformed,
  'facts_malformed': VatFilingProfileProblem.facts,
  'profile_taken': VatFilingProfileProblem.taken,
};

class VatFilingProfileCommands {
  const VatFilingProfileCommands(this._repository);

  final VatFilingProfileRepository _repository;

  /// Keeps [facts] for [countryCode] from their day.
  Future<VatFilingProfileProblem?> save(String workspaceId, {required String countryCode, required VatFilerProfile facts}) =>
      _do('save vat filing profile failed', () async {
        await _repository.save(workspaceId, countryCode: countryCode, facts: facts, requestId: newRequestId());
      });

  /// Retires [id], or brings it back.
  Future<VatFilingProfileProblem?> setRetired(String workspaceId, String id, {required bool retired}) =>
      _do('retire vat filing profile failed', () async {
        await _repository.setRetired(workspaceId, id, retired: retired, requestId: newRequestId());
      });

  Future<VatFilingProfileProblem?> _do(String message, Future<void> Function() action) async {
    final problem = await guardSave(
      domain: 'money',
      message: message,
      action: action,
      problem: (e) => (_reasons[serverErrorDetails(e)] ?? VatFilingProfileProblem.failed).name,
    );
    return problem == null ? null : VatFilingProfileProblem.values.byName(problem);
  }
}
