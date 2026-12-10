// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- what the person does with a meeting, decided here rather than in the sheets: who they may invite, a
// meeting set (refused before it leaves when it breaks a rule), called off, accepted or declined.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/me_meeting.dart';

/// How a save ended.
enum MeMeetingSaved {
  /// Set.
  saved,

  /// It broke a rule (see [meMeetingProblems]): nothing was sent.
  broken,

  /// A guest the person may no longer invite (DKN03): taken away, it can be saved again.
  guestUnavailable,

  /// #4806 -- the person has as many meetings to come as the server keeps (DKN02 `meeting_count`): trying again will not do.
  tooMany,

  /// #4806 -- the server finds the start past (DKN02 `meeting_past`; the device's clock may run ahead).
  past,

  /// #4806 -- the meeting is not there any more (DKN04): called off or gone meanwhile.
  gone,

  /// It did not reach the server, or the server failed (traced).
  failed,
}

class MeMeetingCommands {
  const MeMeetingCommands(this._repository);

  final MeMeetingRepository _repository;

  /// The people the person may invite whose name holds [query].
  Future<List<MeMeetingPerson>> invitable(String query) => _repository.invitable(query.trim());

  /// Sets [draft] when it breaks no rule.
  Future<MeMeetingSaved> save(MeMeetingDraft draft, {required DateTime now, bool keptTimes = false}) async {
    if (meMeetingProblems(draft, now: now, keptTimes: keptTimes).isNotEmpty) return MeMeetingSaved.broken;
    try {
      await _repository.save(draft);
      return MeMeetingSaved.saved;
    } on Object catch (e, st) {
      final refused = switch ((serverErrorCode(e), serverErrorDetails(e))) {
        (DkCode.dkn03, _) => MeMeetingSaved.guestUnavailable,
        (DkCode.dkn02, 'meeting_count') => MeMeetingSaved.tooMany,
        (DkCode.dkn02, 'meeting_past') => MeMeetingSaved.past,
        (DkCode.dkn04, _) => MeMeetingSaved.gone,
        _ => null,
      };
      if (refused != null) {
        TraceLogger.instance.warn('me', 'meeting refused: ${refused.name}', error: e, stackTrace: st);
        return refused;
      }
      TraceLogger.instance.error('me', 'meeting save failed', error: e, stackTrace: st);
      return MeMeetingSaved.failed;
    }
  }

  /// Calls the meeting [id] off: it stays in every guest's calendar, said so.
  Future<void> cancel(String id) => _repository.cancel(id);

  /// Accepts the meeting [id].
  Future<void> accept(String id) => _repository.answer(id, MeMeetingAnswer.accepted);

  /// Declines the meeting [id]: it leaves the person's calendar.
  Future<void> decline(String id) => _repository.answer(id, MeMeetingAnswer.declined);
}
