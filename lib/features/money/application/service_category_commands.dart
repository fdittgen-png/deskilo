// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4529 -- what an owner does to the service categories of a business: add, rename, put in order, retire, bring back. The server
// decides; what it refused is told by the reason it names, never by its sentence.
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../domain/service_category.dart';

/// Why a change of a category was not made.
enum ServiceCategoryProblem {
  /// Another active category already has the name.
  nameTaken,

  /// A category needs a name.
  nameRequired,

  /// The kind of activity is not offered.
  variantUnknown,

  /// A word of the activity is not one of the words of the sessions.
  wordsMalformed,

  /// A booking rule is out of its bounds.
  rulesMalformed,

  /// A room is not one of the business's any more.
  roomUnknown,

  /// A teacher is not one of the business's any more.
  practitionerUnknown,

  /// The business does not give sessions.
  sessionsOff,

  /// Anything else: no right, no connection, a category that is not the business's.
  failed,
}

// the reasons the server names in the detail of its refusal (DKX04, 1018)
const _taken = 'label_taken';
const _required = 'label_required';

// what it names of an activity (1394)
const _activityReasons = {
  'variant_unknown': ServiceCategoryProblem.variantUnknown,
  'words_malformed': ServiceCategoryProblem.wordsMalformed,
  'rules_malformed': ServiceCategoryProblem.rulesMalformed,
  'room_unknown': ServiceCategoryProblem.roomUnknown,
  'practitioner_unknown': ServiceCategoryProblem.practitionerUnknown,
  'sessions_off': ServiceCategoryProblem.sessionsOff,
};

class ServiceCategoryCommands {
  const ServiceCategoryCommands(this._repository);

  final ServiceCategoryRepository _repository;

  /// Every category of [workspaceId], active and retired.
  Future<List<ServiceCategory>> categories(String workspaceId) => _repository.categories(workspaceId);

  /// A new category (no [id]) or the new name of [id], with what [activity] changes of the activity it is. [requestId] is
  /// the id of a save that may be sent again after an answer that did not come; without one each call is a save of its own.
  Future<ServiceCategoryProblem?> save(
    String workspaceId, {
    String? id,
    required String label,
    Map<String, Object?> activity = const {},
    String? requestId,
  }) => _do(
    'save service category failed',
    () async {
      final request = requestId ?? newRequestId();
      await _repository.save(workspaceId, id: id, label: label.trim(), activity: activity, requestId: request);
    },
    requestId: requestId,
  );

  /// Retires [id], or brings it back.
  Future<ServiceCategoryProblem?> setRetired(String workspaceId, String id, {required bool retired}) => _do(
    'retire service category failed',
    () async {
      await _repository.setRetired(workspaceId, id, retired: retired, requestId: newRequestId());
    },
  );

  /// Moves the category at [from] of the active [active] to [to]: each one that is not at its place is saved with it.
  Future<ServiceCategoryProblem?> move(String workspaceId, List<ServiceCategory> active, int from, int to) => _do(
    'order service categories failed',
    () async {
      final moved = [...active];
      moved.insert(to, moved.removeAt(from));
      for (final (i, c) in moved.indexed) {
        if (c.sortOrder != (i + 1) * 10) {
          await _repository.save(workspaceId, id: c.id, label: c.label, sortOrder: (i + 1) * 10, requestId: newRequestId());
        }
      }
    },
  );

  /// Runs [action] and answers why it was not done, or null. [requestId] is given when the same id may be sent again.
  Future<ServiceCategoryProblem?> _do(String message, Future<void> Function() action, {String? requestId}) async {
    final problem = await guardSave(
      domain: 'money',
      message: message,
      action: action,
      requestId: requestId,
      problem: (e) => switch (serverErrorDetails(e)) {
        _taken => ServiceCategoryProblem.nameTaken.name,
        _required => ServiceCategoryProblem.nameRequired.name,
        final detail => (_activityReasons[detail] ?? ServiceCategoryProblem.failed).name,
      },
    );
    return problem == null ? null : ServiceCategoryProblem.values.byName(problem);
  }
}
