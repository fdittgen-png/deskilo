// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- the one door for a billing customer's create and edit. The pure
// rules are checked first (nothing is sent for a draft that cannot be saved);
// the server decides who may and whether the record is still the one that was
// read. The answer is a closed outcome the editor words, never an exception it
// has to guess at.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/billing_customer.dart';

/// What one open editor keeps of the creates that got no answer: what each
/// sent. Nothing proves such a create did not arrive, so the same content
/// saved again is first looked for among the customers; other content is
/// another customer.
class BillingCustomerCreateAttempt {
  final _unanswered = <String>{};
}

class BillingCustomerCommands {
  const BillingCustomerCommands(this._repository);

  final BillingCustomerRepository _repository;

  /// The rules a form shows under its fields.
  Map<String, BillingPartyProblem> check(BillingPartyDraft draft) =>
      validateBillingParty(draft);

  /// Creates a customer with no account. [capacity] is sent only when stated.
  ///
  /// The server keeps no trace of a request, so a create sent twice is two
  /// customers. [attempt] is the editor's memory across its saves: when a
  /// create of this same content got no answer, the customers are read
  /// first and a customer that holds exactly this content is the answer; a
  /// create is sent only when there is none. A read that fails sends
  /// nothing. The read cannot tell the customer that create made from one
  /// that held the same content before it: either is the customer that was
  /// asked for, and no second one is added.
  Future<CommandOutcome<String>> create(
    String workspaceId,
    BillingPartyDraft draft, {
    String? capacity,
    BillingCustomerCreateAttempt? attempt,
  }) async {
    final content = _contentOf(draft, capacity);
    final outcome = await _run(draft, () async {
      if (attempt != null && attempt._unanswered.contains(content)) {
        final made = await _madeWith(workspaceId, content);
        if (made != null) return made;
      }
      return _repository.create(workspaceId, draft, capacity: capacity);
    });
    // Only an answer settles it: done, or refused in the server's words.
    if (outcome is CommandUnreached<String>) {
      attempt?._unanswered.add(content);
    } else {
      attempt?._unanswered.remove(content);
    }
    return outcome;
  }

  /// The billing customer that holds exactly [content], when the business
  /// has one: the thirteen fields of the party as they are sent and stored
  /// (trimmed, the country in capitals) and the capacity, stated or not. A
  /// member that chose a billing identity is never it. Of several, the
  /// first as the server lists them: each is the customer that was asked
  /// for, and another create would only add one more.
  Future<String?> _madeWith(String workspaceId, String content) async {
    for (final party in await _repository.fetch(workspaceId)) {
      if (party.isCustomerOnly &&
          _contentOf(party.draft, party.capacity) == content) {
        return party.subjectId;
      }
    }
    return null;
  }

  /// What a create sends, as one comparable text.
  static String _contentOf(BillingPartyDraft draft, String? capacity) =>
      [...draft.toWire().values, capacity ?? ''].join(_fieldEnd);

  /// Ends each field of [_contentOf]: the unit separator, so that two
  /// fields never read as one longer field.
  static const _fieldEnd = '\u001f';

  /// Edits [existing] at the revision it was read.
  Future<CommandOutcome<String>> save(
    String workspaceId,
    BillingParty existing,
    BillingPartyDraft draft, {
    String? capacity,
  }) => _run(draft, () async {
    final saved = await _repository.save(
      workspaceId,
      existing.subjectId,
      draft,
      expectedRevision: existing.revision,
      capacity: capacity,
    );
    return saved.subjectId;
  });

  /// Checks [draft] first (nothing is sent for one that breaks a rule), then
  /// runs [send]: done with the customer's subject, refused with its
  /// [BillingCustomerRefusal] or [BillingDraftInvalid] as the cause, or not
  /// reached; logged once.
  Future<CommandOutcome<String>> _run(
    BillingPartyDraft draft,
    Future<String> Function() send,
  ) {
    final problems = validateBillingParty(draft);
    if (problems.isNotEmpty) {
      return Future.value(
        CommandRefused(Refusal(cause: BillingDraftInvalid(problems))),
      );
    }
    return runCommand(send, what: 'billing customer not saved');
  }

}
