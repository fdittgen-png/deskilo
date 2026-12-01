// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the one door for a billing customer's link to its business. An id
// that is not an id is refused here, with the words the server gives an id of
// no business (nothing is sent); the server decides the rest. The answer is a
// closed outcome a screen words.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/billing_party_link.dart';

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

/// [text] as a business id, or null when it cannot be one.
String? _businessIdOf(String text) {
  final id = text.trim().toLowerCase();
  return _uuid.hasMatch(id) ? id : null;
}

class BillingPartyLinkCommands {
  const BillingPartyLinkCommands(this._repository);

  final BillingPartyLinkRepository _repository;

  /// The seller asks to link [subjectId] to the business whose id was typed.
  Future<CommandOutcome<BillingPartyLink>> request(
    String workspaceId,
    String subjectId,
    String typedBusinessId,
    String requestId,
  ) {
    final target = _businessIdOf(typedBusinessId);
    if (target == null) {
      return Future.value(
        const CommandRefused(
          Refusal(
            cause: BillingPartyLinkRefusal(
              BillingPartyLinkRefusalKind.unknownBusiness,
            ),
          ),
        ),
      );
    }
    return runCommand(
      () => _repository.request(workspaceId, subjectId, target, requestId),
      what: 'billing customer link not asked',
    );
  }

  /// An admin of the business asked confirms or refuses.
  Future<CommandOutcome<void>> decide(String linkId, {required bool accept}) =>
      runCommand(
        () => _repository.decide(linkId, accept: accept),
        what: 'billing customer link not answered',
      );

  /// Either side ends a link.
  Future<CommandOutcome<void>> revoke(String linkId) => runCommand(
    () => _repository.revoke(linkId),
    what: 'billing customer link not ended',
  );
}

/// Whether a failed read was the server (or the Demo) refusing it, as a link
/// refusal; anything else is a failure the read banner words by its kind.
bool isBillingPartyLinkRefusal(Object error) => switch (appFailureFrom(error)) {
  final Refusal r => billingPartyLinkRefusalKindOf(r) != null,
  _ => false,
};
