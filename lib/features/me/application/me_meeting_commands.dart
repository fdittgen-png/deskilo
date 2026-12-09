// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- what the person does with a meeting, decided here rather than in the sheets: who they may invite, a
// meeting set (refused before it leaves when it breaks a rule), called off, accepted or declined.
import '../domain/me_meeting.dart';

class MeMeetingCommands {
  const MeMeetingCommands(this._repository);

  final MeMeetingRepository _repository;

  /// The people the person may invite whose name holds [query].
  Future<List<MeMeetingPerson>> invitable(String query) => _repository.invitable(query.trim());

  /// Sets [draft] when it breaks no rule (see [meMeetingProblems]); answers its id, or null with nothing sent.
  Future<String?> save(MeMeetingDraft draft, {required DateTime now, bool keptTimes = false}) async =>
      meMeetingProblems(draft, now: now, keptTimes: keptTimes).isEmpty ? _repository.save(draft) : null;

  /// Calls the meeting [id] off: it stays in every guest's calendar, said so.
  Future<void> cancel(String id) => _repository.cancel(id);

  /// Accepts the meeting [id].
  Future<void> accept(String id) => _repository.answer(id, MeMeetingAnswer.accepted);

  /// Declines the meeting [id]: it leaves the person's calendar.
  Future<void> decline(String id) => _repository.answer(id, MeMeetingAnswer.declined);
}
