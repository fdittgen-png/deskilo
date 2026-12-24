// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with a linked business: writing to who agreed to the link, and a new customer or supplier from the
// code of a business. A text that cannot be a code is refused here with the words of a code that names nobody.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/billing_party_link.dart';

/// What a person does over a link between two businesses.
class BusinessLinkCommands {
  const BusinessLinkCommands(this._repository);

  final BusinessLinkRepository _repository;

  /// Writes [body] to the person who agreed to the link; the conversation to open.
  Future<CommandOutcome<String>> write(String linkId, String body) =>
      runCommand(() => _repository.write(linkId, body), what: 'linked business not written to');

  /// Makes a customer or a supplier of [workspaceId] from the code that was typed, and asks for its link; the same
  /// [requestId] again answers the same record.
  Future<CommandOutcome<NewLinkedRecord>> newRecord(
    String workspaceId,
    NewLinkedRecordKind kind,
    String typedCode,
    String requestId,
  ) {
    final code = billingPartyLinkCodeOf(typedCode);
    if (code == null) {
      const cause = BillingPartyLinkRefusal(BillingPartyLinkRefusalKind.unknownBusiness);
      return Future.value(const CommandRefused(Refusal(cause: cause)));
    }
    return runCommand(
      () => _repository.newRecord(workspaceId, kind, code, requestId),
      what: 'no record made from a code',
    );
  }
}
