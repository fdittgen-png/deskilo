// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- a meeting between people, outside any business: its organiser sets it in their own calendar and invites
// people they share a business with who allow it (me_meeting_save_v1, 1134); each guest accepts or declines it in theirs.
// Pure Dart: the rules a meeting keeps are checked here before the server checks them again.
import '../../../core/failure/app_failure.dart' show TypedRefusal;

/// What a guest answered.
enum MeMeetingAnswer {
  pending('pending'),
  accepted('accepted'),
  declined('declined'),

  /// An answer this app does not know: shown as none, and nothing follows from it.
  unknown('');

  const MeMeetingAnswer(this.wire);

  final String wire;

  /// An answer this app does not know is read as [unknown].
  static MeMeetingAnswer of(String? wire) =>
      values.firstWhere((a) => a != unknown && a.wire == wire, orElse: () => unknown);
}

/// Someone who can be invited, or a guest of a meeting.
class MeMeetingPerson {
  const MeMeetingPerson({
    required this.id,
    required this.name,
    this.answer = MeMeetingAnswer.pending,
    this.spaces = const [],
  });

  /// Empty for a guest seen by another guest: only the organiser handles guests.
  final String id;
  final String name;
  final MeMeetingAnswer answer;

  /// #5223 -- the businesses the organiser shares with this person (at most three), what tells two namesakes apart;
  /// empty where it is not known (a guest of a meeting read back).
  final List<String> spaces;
}

/// A meeting as its reader may see it.
class MeMeeting {
  const MeMeeting({
    required this.id,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    required this.mine,
    required this.organiser,
    this.place = '',
    this.link = '',
    this.note = '',
    this.cancelled = false,
    this.answer,
    this.guests = const [],
    this.otherGuests = 0,
    this.revision,
  });

  final String id;

  /// Which save of the meeting this is, counted up by each; null where the installation does not tell.
  final int? revision;
  final String title;
  final DateTime startsAt;
  final DateTime endsAt;
  final String place;

  /// An https address to join it at, or empty.
  final String link;
  final String note;
  final bool cancelled;

  /// Whether the reader organises it.
  final bool mine;

  /// The organiser's name.
  final String organiser;

  /// The reader's own answer, when they are a guest.
  final MeMeetingAnswer? answer;

  /// The guests whose name the reader may see (the organiser: with their answers).
  final List<MeMeetingPerson> guests;

  /// The guests whose name the reader may not see: counted only.
  final int otherGuests;
}

/// A meeting being set: a new one ([id] null) or one its organiser changes.
class MeMeetingDraft {
  const MeMeetingDraft({
    required this.requestId,
    this.id,
    this.revision,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    this.place = '',
    this.link = '',
    this.note = '',
    this.guests = const [],
  });

  /// The id of the intent behind this draft: sent again with it after a lost answer, the meeting is there once.
  final String requestId;
  final String? id;

  /// The [MeMeeting.revision] the change was made from; null for a new meeting.
  final int? revision;
  final String title;
  final DateTime startsAt;
  final DateTime endsAt;
  final String place;
  final String link;
  final String note;

  /// The ids of the guests.
  final List<String> guests;
}

/// What a save answers: the meeting's [id], its [revision] after the save, and the kept guests it left out because they
/// no longer accept invitations ([dropped]). Null says that the installation does not tell.
typedef MeMeetingSaveAnswer = ({String id, int? revision, List<String>? dropped});

/// What a draft breaks, field by field.
enum MeMeetingProblem { title, ends, starts, link, place, note, guests }

/// The most guests of one meeting, the longest meeting, and the lengths of its words (as 1134 keeps them).
const meMeetingMaxGuests = 50;
const _maxLength = Duration(days: 7);
const meMeetingMaxTitle = 200;
const meMeetingMaxPlace = 200;
const meMeetingMaxNote = 2000;
const meMeetingMaxLink = 500;

/// How long a new meeting lasts until its organiser says otherwise.
const meMeetingDefaultLength = Duration(hours: 1);

/// The meeting is not there for the person: it never was, it is not theirs, or its organiser and they block each other
/// (the server says so in the same words for each, DKN04).
final class MeMeetingGone implements TypedRefusal {
  const MeMeetingGone();
}

/// What [draft] breaks. A meeting set from now on starts no earlier than an hour ago (the server's grace) and ends after
/// now; one left at its times ([keptTimes]) keeps them, even once past.
Set<MeMeetingProblem> meMeetingProblems(MeMeetingDraft draft, {required DateTime now, bool keptTimes = false}) {
  final title = draft.title.trim();
  final link = draft.link.trim();
  return {
    if (title.isEmpty || title.length > meMeetingMaxTitle) MeMeetingProblem.title,
    if (!draft.endsAt.isAfter(draft.startsAt) || draft.endsAt.difference(draft.startsAt) > _maxLength)
      MeMeetingProblem.ends,
    if (!keptTimes && (draft.startsAt.isBefore(now.subtract(const Duration(hours: 1))) || !draft.endsAt.isAfter(now)))
      MeMeetingProblem.starts,
    if (link.isNotEmpty && (!_linkIsAddress(link) || link.length > meMeetingMaxLink)) MeMeetingProblem.link,
    if (draft.place.length > meMeetingMaxPlace) MeMeetingProblem.place,
    if (draft.note.length > meMeetingMaxNote) MeMeetingProblem.note,
    if (draft.guests.toSet().length > meMeetingMaxGuests) MeMeetingProblem.guests,
  };
}

/// #4807 -- a meeting link is an https address with a host and no space: `https://` alone or `https://my room` is not.
bool _linkIsAddress(String link) {
  final uri = Uri.tryParse(link);
  return !link.contains(RegExp(r'\s')) && uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
}

/// The person's meetings, read and set for the person only.
abstract interface class MeMeetingRepository {
  /// The people the person may invite whose name holds [query]: at most fifty.
  Future<List<MeMeetingPerson>> invitable(String query);

  /// The meeting [id] as the person may see it.
  Future<MeMeeting> read(String id);

  /// Sets [draft], once for its request: the same save again is answered again. Content made from an older revision by
  /// another request is refused.
  Future<MeMeetingSaveAnswer> save(MeMeetingDraft draft);

  /// Calls the meeting [id] off.
  Future<void> cancel(String id);

  /// The person's answer to the meeting [id].
  Future<void> answer(String id, MeMeetingAnswer answer);
}
