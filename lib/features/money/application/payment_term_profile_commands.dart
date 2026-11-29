// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4522 -- what an owner does to the payment-term profiles of a business: add, change, make one the default, retire, bring back;
// and what an authorised admin asks for a member. The server decides; what it refused is told by its reason, never by its sentence.
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../domain/payment_term_profile.dart';

/// Why a change of a profile was not made.
enum PaymentTermProfileProblem {
  /// Another active profile already has the name.
  nameTaken,

  /// A profile that is not built in needs a name.
  nameRequired,

  /// A term or a discount's days outside 0..365.
  daysInvalid,

  /// A discount without its days, or days without a discount.
  discountInvalid,

  /// The default is not retired.
  defaultRetired,

  /// Anything else: no right, no connection, a profile that is not the business's.
  failed,
}

class PaymentTermProfileCommands {
  const PaymentTermProfileCommands(this._repository);

  final PaymentTermProfileRepository _repository;

  /// A new profile (no [id]) or the new values of [id].
  Future<PaymentTermProfileProblem?> save(
    String workspaceId, {
    String? id,
    required PaymentTermProfileDraft draft,
  }) => _do(
    'save payment-term profile failed',
    () => _repository.save(
      workspaceId,
      id: id,
      draft: draft,
      requestId: newRequestId(),
    ),
  );

  /// Retires [id], or brings it back.
  Future<PaymentTermProfileProblem?> setRetired(
    String workspaceId,
    String id, {
    required bool retired,
  }) => _do(
    'retire payment-term profile failed',
    () => _repository.setRetired(
      workspaceId,
      id,
      retired: retired,
      requestId: newRequestId(),
    ),
  );

  /// Asks that [memberId] be due after [profileId] (null: the business's default).
  Future<PaymentTermProfileProblem?> requestMemberProfile(
    String memberId, {
    required String? profileId,
    String reason = '',
  }) => _do(
    'request member payment-term profile failed',
    () => _repository.requestMemberProfile(
      memberId,
      profileId: profileId,
      reason: reason,
    ),
  );

  Future<PaymentTermProfileProblem?> _do(
    String message,
    Future<Object?> Function() action,
  ) async {
    final problem = await guardSave(
      domain: 'money',
      message: message,
      action: action,
      problem: (e) => _problemOf(serverErrorDetails(e)).name,
    );
    return problem == null
        ? null
        : PaymentTermProfileProblem.values.byName(problem);
  }
}

// the reasons the server names in the detail of its refusal (DKX03, 1013)
const _taken = 'label_taken';
const _required = 'label_required';
const _days = 'days_invalid';
const _discount = 'discount_invalid';
const _default = 'default_retired';

/// The problem a refusal names.
PaymentTermProfileProblem _problemOf(String? detail) => switch (detail) {
  _taken => PaymentTermProfileProblem.nameTaken,
  _required => PaymentTermProfileProblem.nameRequired,
  _days => PaymentTermProfileProblem.daysInvalid,
  _discount => PaymentTermProfileProblem.discountInvalid,
  _default => PaymentTermProfileProblem.defaultRetired,
  _ => PaymentTermProfileProblem.failed,
};
