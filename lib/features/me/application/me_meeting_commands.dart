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
      if (serverErrorCode(e) == DkCode.dkn03) {
        TraceLogger.instance.warn('me', 'meeting guest no longer invitable', error: e, stackTrace: st);
        return MeMeetingSaved.guestUnavailable;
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
