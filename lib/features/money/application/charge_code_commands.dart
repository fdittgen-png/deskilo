// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person who may change the settings does to the kinds of delivery charge: make one, change one, switch it off. The
// server decides; what it refused is told by the field its answer names.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/guarded.dart';
import '../domain/charge_code.dart';

/// The one command of the charge codes.
class ChargeCodeCommands {
  const ChargeCodeCommands(this._repository);

  final ChargeCodeRepository _repository;

  /// Saves [code] at the revision it was read at; null when it was done, else why it was not. [requestId] stays the same
  /// while the same content is sent again, so that a save sent twice makes one code.
  Future<ChargeCodeProblem?> save(String workspaceId, ChargeCode code, {required String requestId}) async {
    final problem = await guardSave(
      domain: 'money',
      message: 'save charge code failed',
      action: () => _repository.save(workspaceId, code, requestId: requestId),
      problem: (e) => _problemOf(serverErrorCode(e), serverErrorDetails(e)).name,
    );
    return problem == null ? null : ChargeCodeProblem.values.byName(problem);
  }

  /// The problem the refusal [code] with its [detail] says.
  static ChargeCodeProblem _problemOf(String? code, Object? detail) => switch ((code, detail)) {
    (DkCode.dkq06, 'code') => ChargeCodeProblem.codeInvalid,
    (DkCode.dkq06, 'code_taken') => ChargeCodeProblem.codeTaken,
    (DkCode.dkq06, 'label') => ChargeCodeProblem.labelInvalid,
    (DkCode.dkq06, 'vat_rate_id') => ChargeCodeProblem.rateMissing,
    (DkCode.dkq06, 'vat_with') => ChargeCodeProblem.goesWithInvalid,
    (DkCode.dkq06, 'amount_minor') => ChargeCodeProblem.amountInvalid,
    (DkCode.dkq06, 'free_from_minor') => ChargeCodeProblem.freeFromInvalid,
    (DkCode.dkq01 || DkCode.dkq02, _) => ChargeCodeProblem.stale,
    _ => ChargeCodeProblem.failed,
  };
}
