// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person who manages the billing customers does to a customer's
// contacts, and what the order editor asks of them. The server decides; what
// it refused is told by one of a few reasons, read from the field its refusal
// names, never from its sentence.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../domain/customer_contact.dart';

/// Why a change of a contact was not made.
enum CustomerContactProblem {
  /// A contact needs a name of at most 120 characters.
  nameRequired,

  /// The e-mail is not an address.
  emailInvalid,

  /// The function, the phone or the note is too long.
  tooLong,

  /// Someone changed the contact since it was read.
  stale,

  /// Anything else: no right, sales orders off, no connection, a contact or a customer that is not the business's.
  failed,
}

/// What a save answered: the contact as saved, or why it was not.
typedef CustomerContactSaved = ({CustomerContact? saved, CustomerContactProblem? problem});

/// The commands and reads of a customer's contacts.
class CustomerContactCommands {
  const CustomerContactCommands(this._repository);

  final CustomerContactRepository _repository;

  /// Every contact of [subjectId], retired ones included.
  Future<List<CustomerContact>> contacts(String workspaceId, String subjectId) =>
      _repository.contacts(workspaceId, subjectId);

  /// The persons an order of [subjectId] may name, in the order the server offers them.
  Future<List<OrderContactSuggestion>> suggestions(String workspaceId, String subjectId) =>
      _repository.suggestions(workspaceId, subjectId);

  /// Saves [draft] under a new request; answers the contact as saved, or the problem when it was not.
  Future<CustomerContactSaved> save(String workspaceId, CustomerContactDraft draft) async {
    CustomerContact? saved;
    final problem = await _do('save customer contact failed', () async {
      saved = await _repository.save(workspaceId, draft, requestId: newRequestId());
    });
    return (saved: problem == null ? saved : null, problem: problem);
  }

  /// Retires the contact [id], or brings it back; null when done.
  Future<CustomerContactProblem?> setRetired(String workspaceId, String id, {required bool retired}) => _do(
    'retire customer contact failed',
    () => _repository.setRetired(workspaceId, id, retired: retired, requestId: newRequestId()),
  );

  /// Erases the contact [id]; null when done.
  Future<CustomerContactProblem?> erase(String workspaceId, String id) =>
      _do('erase customer contact failed', () => _repository.erase(workspaceId, id, requestId: newRequestId()));

  /// Runs [action]; null when it was done, else the problem its refusal names.
  Future<CustomerContactProblem?> _do(String message, Future<void> Function() action) async {
    final problem = await guardSave(
      domain: 'money',
      message: message,
      action: action,
      problem: (e) => switch ((serverErrorCode(e), serverErrorDetails(e))) {
        (DkCode.dkq02, _) => CustomerContactProblem.stale.name,
        (DkCode.dkq06, 'name') => CustomerContactProblem.nameRequired.name,
        (DkCode.dkq06, 'email') => CustomerContactProblem.emailInvalid.name,
        (DkCode.dkq06, 'function' || 'phone' || 'note') => CustomerContactProblem.tooLong.name,
        _ => CustomerContactProblem.failed.name,
      },
    );
    return problem == null ? null : CustomerContactProblem.values.byName(problem);
  }
}
