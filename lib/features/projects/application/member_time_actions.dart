// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a member does with their own time, and what was learned over every press of Save of its form: when the answer to the
// first press was lost and something else was typed before the second, the server holds the time as first sent. It is then
// taken back and sent again with the last values, so there is one time and one request.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../data/member_time_repository.dart';
import '../domain/member_time.dart';
import 'member_time_refusal.dart';

/// What is known of the time a form files under [id].
class MemberTimeFiling {
  /// The filing of new time, under an id of its own.
  MemberTimeFiling.fresh() : id = newRequestId(), _stands = false;

  /// The filing of time that was timed, under the [id] it has had since it began: however often it is sent, there is one.
  MemberTimeFiling.timed(this.id) : _stands = false;

  /// The filing of [time], which came back and is sent again.
  MemberTimeFiling.of(MemberTime time) : id = time.id, _stands = true;

  final String id;

  /// The server holds a time under [id].
  bool _stands;

  /// Files [draft], which carries [id].
  Future<void> file(MemberTimeRepository repository, String workspace, MemberTimeDraft draft) async {
    if (!_stands) {
      try {
        return await repository.add(workspace, draft);
      } on Object catch (e, st) {
        if (serverErrorCode(e) != DkCode.dkg30) rethrow;
        _note('filed before with other values', e, st);
        _stands = true;
      }
    }
    try {
      await repository.submit(workspace, draft);
    } on Object catch (e, st) {
      if (!memberTimeWaits(e)) rethrow;
      // an earlier press was filed after all: what waits there is not what the person says now
      _note('waits with other values', e, st);
      await repository.withdraw(workspace, id: draft.id, project: draft.project);
      await repository.submit(workspace, draft);
    }
  }

  /// Leaves a line on what the server held already.
  static void _note(String message, Object error, StackTrace stackTrace) =>
      TraceLogger.instance.log(TraceLevel.info, 'projects', message, error: error, stackTrace: stackTrace);
}

/// The acts of a member on their own time in one workspace; a refusal is thrown to the caller.
class MemberTimeActions {
  const MemberTimeActions(this._repository);

  final MemberTimeRepository _repository;

  /// Files [draft]; [filing] knows what earlier presses of Save came to.
  Future<void> save(String workspace, MemberTimeDraft draft, MemberTimeFiling filing) =>
      filing.file(_repository, workspace, draft);

  /// Takes [time] back before it is decided.
  Future<void> withdraw(String workspace, MemberTime time) =>
      _repository.withdraw(workspace, id: time.id, project: time.project);

  /// Takes [time], which came back, out for good.
  Future<void> remove(String workspace, MemberTime time) =>
      _repository.remove(workspace, id: time.id, project: time.project);

  /// Takes the event [task], which the member made of their own booking, off its project; the booking stays.
  Future<void> removeTask(String workspace, MemberTask task) =>
      _repository.remove(workspace, id: task.id, project: task.project);
}
