// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the one door for a billing customer's link to its business. A code
// that cannot be a link code is refused here, with the words the server gives a
// code of no business (nothing is sent); the server decides the rest (#4565).
// The answer is a closed outcome a screen words.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/billing_party_link.dart';
import '../domain/business_link.dart';

class BillingPartyLinkCommands {
  const BillingPartyLinkCommands(this._repository);

  final BillingPartyLinkRepository _repository;

  /// The seller asks to link [subjectId] to the business whose code was typed.
  Future<CommandOutcome<BillingPartyLink>> request(
    String workspaceId,
    String subjectId,
    String typedCode,
    String requestId,
  ) {
    final code = billingPartyLinkCodeOf(typedCode);
    if (code == null) {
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
      () => _repository.request(workspaceId, subjectId, code, requestId),
      what: 'billing customer link not asked',
    );
  }

  /// An admin of the business asked confirms or refuses.
  /// [mirror] is the opposite direction, confirmed with the same decision.
  Future<CommandOutcome<MirrorOutcome>> decide(
    String linkId, {
    required bool accept,
    MirrorChoice mirror = const MirrorChoice.none(),
  }) =>
      runCommand(
        () => _repository.decide(linkId, accept: accept, mirror: mirror),
        what: 'billing customer link not answered',
      );

  /// Either side ends a link.
  Future<CommandOutcome<void>> revoke(String linkId) => runCommand(
    () => _repository.revoke(linkId),
    what: 'billing customer link not ended',
  );

  /// An admin of the business makes a link code for a supplier.
  Future<CommandOutcome<MadeBillingPartyLinkCode>> makeCode(
    String workspaceId,
    String requestId,
  ) => runCommand(
    () => _repository.makeCode(workspaceId, requestId),
    what: 'link code not made',
  );

  /// An admin of the business revokes a code it made.
  Future<CommandOutcome<void>> revokeCode(String codeId) => runCommand(
    () => _repository.revokeCode(codeId),
    what: 'link code not revoked',
  );
}

/// Whether a failed read was the server (or the Demo) refusing it, as a link
/// refusal; anything else is a failure the read banner words by its kind.
bool isBillingPartyLinkRefusal(Object error) => switch (appFailureFrom(error)) {
  final Refusal r => billingPartyLinkRefusalKindOf(r) != null,
  _ => false,
};
