// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- what the person does with a meeting, decided here rather than in the sheets: who they may invite, a
// meeting set (refused before it leaves when it breaks a rule), called off, accepted or declined.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../data/me_meeting_refusal.dart';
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

  /// #4806 -- a guest already holds the most open invitations from this organiser (DKN03 `guest_invitations_cap`):
  /// removing them is not what helps, waiting for their answers is.
  guestInvitationsCap,

  /// It did not reach the server, or the server failed (traced).
  failed,
}

/// #4806 -- how a save ended, the guest a refusal names, and the guests the server left out of a saved meeting (a kept
/// guest who no longer accepts invitations).
typedef MeMeetingSaveResult = ({
  MeMeetingSaved outcome,
  String? guest,
  List<String> dropped,
});

MeMeetingSaveResult _result(
  MeMeetingSaved outcome, {
  String? guest,
  List<String> dropped = const [],
}) => (outcome: outcome, guest: guest, dropped: dropped);


class MeMeetingCommands {
  const MeMeetingCommands(this._repository);

  final MeMeetingRepository _repository;

  /// The people the person may invite whose name holds [query].
  Future<List<MeMeetingPerson>> invitable(String query) => _repository.invitable(query.trim());

  /// Sets [draft] when it breaks no rule.
  Future<MeMeetingSaveResult> save(MeMeetingDraft draft, {required DateTime now, bool keptTimes = false}) async {
    if (meMeetingProblems(draft, now: now, keptTimes: keptTimes).isNotEmpty) return _result(MeMeetingSaved.broken);
    final String id;
    try {
      id = await _repository.save(draft);
    } on Object catch (e, st) {
      final named = meMeetingRefusalOf(serverErrorDetails(e));
      final refused = switch ((serverErrorCode(e), named.reason)) {
        (DkCode.dkn03, MeMeetingRefusalReason.guestInvitationsCap) => MeMeetingSaved.guestInvitationsCap,
        (DkCode.dkn03, _) => MeMeetingSaved.guestUnavailable,
        (DkCode.dkn02, MeMeetingRefusalReason.meetingCount) => MeMeetingSaved.tooMany,
        (DkCode.dkn02, MeMeetingRefusalReason.meetingPast) => MeMeetingSaved.past,
        (DkCode.dkn04, _) => MeMeetingSaved.gone,
        _ => null,
      };
      if (refused != null) {
        TraceLogger.instance.warn('me', 'meeting refused: ${refused.name}', error: e, stackTrace: st);
        return _result(refused, guest: named.guest);
      }
      TraceLogger.instance.error('me', 'meeting save failed', error: e, stackTrace: st);
      return _result(MeMeetingSaved.failed);
    }
    // #4806 -- the server leaves out a kept guest who no longer accepts invitations: read back who is invited
    if (draft.guests.isEmpty) return _result(MeMeetingSaved.saved);
    try {
      final kept = {for (final g in (await _repository.read(id)).guests) g.id};
      return _result(
        MeMeetingSaved.saved,
        dropped: [for (final g in draft.guests) if (!kept.contains(g)) g],
      );
    } on Object catch (e, st) {
      // saved; who was left out is only not known
      TraceLogger.instance.warn('me', 'meeting read back failed', error: e, stackTrace: st);
      return _result(MeMeetingSaved.saved);
    }
  }

  /// #4921 -- moves the meeting [id] by [days] whole days, everything else kept, its guests told as by any change.
  /// Null when the reader does not organise it: only its organiser moves a meeting.
  Future<MeMeetingSaveResult?> moveByDays(String id, int days, {required DateTime now}) async {
    final MeMeeting m;
    try {
      m = await _repository.read(id);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('me', 'meeting read before a move failed', error: e, stackTrace: st);
      return _result(MeMeetingSaved.failed);
    }
    if (!m.mine) return null;
    final shift = Duration(days: days);
    return save(
      MeMeetingDraft(
        id: m.id,
        title: m.title,
        startsAt: m.startsAt.add(shift),
        endsAt: m.endsAt.add(shift),
        place: m.place,
        link: m.link,
        note: m.note,
        guests: [for (final g in m.guests) if (g.id.isNotEmpty) g.id],
      ),
      now: now,
    );
  }

  /// Calls the meeting [id] off: it stays in every guest's calendar, said so.
  Future<void> cancel(String id) => _repository.cancel(id);

  /// Accepts the meeting [id].
  Future<void> accept(String id) => _repository.answer(id, MeMeetingAnswer.accepted);

  /// Declines the meeting [id]: it leaves the person's calendar.
  Future<void> decline(String id) => _repository.answer(id, MeMeetingAnswer.declined);
}
