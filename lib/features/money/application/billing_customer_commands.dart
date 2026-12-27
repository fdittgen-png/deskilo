// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- the one door for a billing customer's create and edit. The pure
// rules are checked first (nothing is sent for a draft that cannot be saved);
// the server decides who may and whether the record is still the one that was
// read. The answer is a closed outcome the editor words, never an exception it
// has to guess at.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/ids/request_id.dart';
import '../domain/billing_customer.dart';
import 'customer_group_commands.dart';
import 'sales_policy_commands.dart';

/// What one open editor, or the page that makes a customer a member, keeps across its saves: a request id per content it
/// asked to create. The same content keeps its id, so a create sent again
/// after a lost answer is answered with the customer the first one made
/// (1099), also after other content was tried in between; other content is
/// another request.
class BillingCustomerCreateAttempt {
  final _ids = <String, String>{};

  String _idFor(String content) => _ids.putIfAbsent(content, newRequestId);
}

class BillingCustomerCommands {
  const BillingCustomerCommands(this._repository);

  final BillingCustomerRepository _repository;

  /// The groups of these customers, and putting a customer in one.
  CustomerGroupCommands get groups => CustomerGroupCommands(_repository.groups);

  /// Whether one of these customers may be delivered in parts.
  SalesPolicyCommands get policies => SalesPolicyCommands(_repository.policies);

  /// The rules a form shows under its fields.
  Map<String, BillingPartyProblem> check(BillingPartyDraft draft) =>
      validateBillingParty(draft);

  /// Creates a customer with no account. [capacity] is sent only when stated.
  ///
  /// The server makes one customer per request id. [attempt] is the editor's
  /// memory across its saves: the same content saved again after an answer
  /// that never came is sent with the same id, and the server answers it with
  /// the customer the first save made, never a second one. Without an
  /// [attempt] each call is a request of its own.
  Future<CommandOutcome<String>> create(
    String workspaceId,
    BillingPartyDraft draft, {
    String? capacity,
    BillingCustomerCreateAttempt? attempt,
  }) {
    final requestId = attempt?._idFor(_contentOf(draft, capacity)) ?? newRequestId();
    return _run(
      draft,
      () => _repository.create(workspaceId, draft, requestId: requestId, capacity: capacity),
    );
  }

  /// What a create sends, as one comparable text: the thirteen fields as they
  /// are stored (trimmed, the country in capitals) and the capacity.
  static String _contentOf(BillingPartyDraft draft, String? capacity) =>
      [...draft.toWire().values, capacity ?? ''].join(_fieldEnd);

  /// Ends each field of [_contentOf]: the unit separator, so that two
  /// fields never read as one longer field.
  static const _fieldEnd = '\u001f';

  /// #4642 -- archives [existing] ([archived] true) or takes it back, at the
  /// revision it was read: done, refused with its [BillingCustomerRefusal], or
  /// not reached.
  Future<CommandOutcome<void>> archive(
    String workspaceId,
    BillingParty existing, {
    required bool archived,
  }) => runCommand(
    () => _repository.archive(
      workspaceId,
      existing.subjectId,
      archived: archived,
      expectedRevision: existing.revision,
    ),
    what: 'billing customer not archived',
  );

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

  /// Makes [customer] a member at the revision it was read. [keepAccess] answers whether the access to the invoices stays;
  /// null where nobody has it. [attempt] is the page's memory: the same answer sent again after one that never came goes
  /// with the same request, so the server makes one member; another answer, or the record read again, is another request.
  Future<CommandOutcome<void>> becomeMember(
    String workspaceId,
    BillingParty customer, {
    required BillingCustomerCreateAttempt attempt,
    bool? keepAccess,
  }) => runCommand(
    () => _repository.becomeMember(
      workspaceId,
      customer.subjectId,
      expectedRevision: customer.revision,
      requestId: attempt._idFor([customer.subjectId, customer.revision, keepAccess].join('|')),
      keepAccess: keepAccess,
    ),
    what: 'customer not made a member',
  );

  /// Reads what decides whether [memberId], who leaves or left, is proposed as a customer.
  Future<CommandOutcome<FormerMemberFacts>> formerMemberFacts(String workspaceId, String memberId) =>
      runCommand(() => _repository.formerMemberFacts(workspaceId, memberId), what: 'former member not read');

  /// Keeps [memberId], who left, as a customer at the revision [facts] were read; done with whether the choice waits for a
  /// validator. [attempt] is the page's memory: sent again after an answer that never came, it is the same request.
  Future<CommandOutcome<bool>> staysCustomer(
    String workspaceId,
    String memberId, {
    required FormerMemberFacts facts,
    required BillingCustomerCreateAttempt attempt,
  }) => runCommand(
    () => _repository.staysCustomer(
      workspaceId,
      memberId,
      expectedRevision: facts.revision,
      requestId: attempt._idFor(['stays', memberId, facts.revision].join('|')),
    ),
    what: 'former member not kept as a customer',
  );

  /// Reads the customer [subjectId] again, after somebody else changed the record; null when they are no longer listed.
  Future<CommandOutcome<BillingParty?>> readAgain(String workspaceId, String subjectId) => runCommand(
    () async => (await _repository.fetch(workspaceId)).where((c) => c.subjectId == subjectId).firstOrNull,
    what: 'changed customer not read again',
  );

  /// Sets how [subjectId] usually pays to [method] (null: none): done, refused with its [BillingCustomerRefusal], or
  /// not reached. Sent on its own after the customer's identity was saved, since the identity and the method are two
  /// commands of the server.
  Future<CommandOutcome<void>> setPaymentMethod(String workspaceId, String subjectId, PaymentMethod? method) =>
      runCommand(
        () => _repository.setPaymentMethod(workspaceId, subjectId, method),
        what: 'billing customer payment method not saved',
      );

  /// Makes the one-time customer [subjectId] a regular one, listed and offered as any customer.
  Future<CommandOutcome<void>> keepOneTime(String workspaceId, String subjectId) => runCommand(
    () => _repository.keepOneTime(workspaceId, subjectId),
    what: 'one-time customer not kept',
  );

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
