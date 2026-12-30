// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- the Demo person's meetings, kept in memory as me_meeting_save_v2 keeps them on the server: a save sent
// again is one meeting, a change made from an older revision is refused; the persona
// invites the people it shares a house with (every one of them allows it in the Demo); a new time asks every guest
// again; a meeting called off stays in its calendar, said so; a declined one leaves the guest's calendar. Seeded with
// one meeting the persona organises tomorrow and one it is invited to the day after.
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/me/domain/me_meeting.dart';
import '../../codes/dk_code.dart';
import '../../text/collation.dart';
import '../demo_clock.dart';
import '../demo_fixture.dart';
import '../demo_spaces.dart';

/// One meeting as the Demo keeps it.
class _Meeting {
  _Meeting({required this.id, required this.organiser, required this.draft, required this.guests})
    : request = draft.requestId,
      lastRequest = draft.requestId;

  final String id;
  final String organiser;
  MeMeetingDraft draft;

  /// The guests' answers by user id.
  final Map<String, MeMeetingAnswer> guests;
  bool cancelled = false;

  /// The request that made it: sent again, it finds it.
  final String request;

  /// The request of the save that stands, and the guests it left out, for the same answer again.
  String lastRequest;
  List<String> leftOut = const [];

  /// Counted up by each save.
  int revision = 1;

  /// What a save of it answers that left [dropped] out.
  MeMeetingSaveAnswer saved(List<String> dropped) => (id: id, revision: revision, dropped: dropped);

  /// Whether it stands already as [other] asks, whose guests are those it has and those [dropped].
  bool standsAs(MeMeetingDraft other, List<String> dropped) {
    final asked = other.guests.toSet(), known = {...guests.keys, ...dropped};
    return asked.length == known.length &&
        asked.containsAll(known) &&
        (other.title, other.place, other.link, other.note) == (draft.title, draft.place, draft.link, draft.note) &&
        other.startsAt.isAtSameMomentAs(draft.startsAt) &&
        other.endsAt.isAtSameMomentAs(draft.endsAt);
  }
}

class DemoMeMeetings implements MeMeetingRepository {
  /// The one set of meetings of [fixture]: its calendar and its meetings read the same.
  factory DemoMeMeetings.of(DemoFixture fixture) => _byFixture[fixture] ??= DemoMeMeetings(fixture);

  DemoMeMeetings(this.fixture) {
    final people = _people();
    if (people.isEmpty) return;
    final now = demoSeedNow;
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 10);
    _meetings.add(_Meeting(
      id: 'demo-meeting-1',
      organiser: _me,
      draft: MeMeetingDraft(
        requestId: 'demo-request-1',
        title: 'Project review',
        startsAt: tomorrow,
        endsAt: tomorrow.add(meMeetingDefaultLength),
        place: 'Café du Marché',
      ),
      guests: {people.first.id: MeMeetingAnswer.accepted},
    ));
    final after = DateTime(now.year, now.month, now.day + 2, 14);
    _meetings.add(_Meeting(
      id: 'demo-meeting-2',
      organiser: people.first.id,
      draft: MeMeetingDraft(
        requestId: 'demo-request-2',
        title: 'Coffee and planning',
        startsAt: after,
        endsAt: after.add(meMeetingDefaultLength),
      ),
      guests: {_me: MeMeetingAnswer.pending},
    ));
  }

  static final _byFixture = Expando<DemoMeMeetings>();

  final DemoFixture fixture;
  final _meetings = <_Meeting>[];
  var _next = 3;

  String get _me => fixture.profiles.myUserId;

  String _name(String userId) =>
      [for (final p in fixture.profiles.profiles) if (p.id == userId) p.fullName].firstOrNull ?? '';

  /// The people the persona shares a house with, each once, by name.
  List<MeMeetingPerson> _people() {
    final names = <String, String>{};
    // #5223 -- as the server: each person once, by account, with the businesses the persona shares with them
    final shared = <String, Set<String>>{};
    for (final key in DemoSpaceKey.values) {
      final space = fixture.space(key).workspaces;
      if (space.myMember.userId != _me || space.myMember.status.name != 'active') continue;
      final business = space.workspaces.where((w) => w.id == space.myMember.workspaceId).firstOrNull?.name ?? '';
      for (final m in space.otherMembers) {
        final name = _name(m.userId);
        if (m.isManaged || m.userId == _me || name.isEmpty) continue;
        names[m.userId] = name;
        (shared[m.userId] ??= <String>{}).add(business);
      }
    }
    return [
      for (final MapEntry(key: id, value: name) in names.entries)
        MeMeetingPerson(
          id: id,
          name: name,
          spaces: ([...shared[id]!.where((b) => b.isNotEmpty)]..sort()).take(3).toList(),
        ),
    ]..sort((a, b) => compareNames(a.name, b.name));
  }

  _Meeting _seen(String id) => _meetings.firstWhere(
    (m) => m.id == id && (m.organiser == _me || m.guests.containsKey(_me)),
    orElse: () => throw StateError('no such meeting'),
  );

  @override
  Future<List<MeMeetingPerson>> invitable(String query) async => [
    for (final p in _people())
      if (foldForSearch(p.name).contains(foldForSearch(query.trim()))) p,
  ];

  @override
  Future<MeMeeting> read(String id) async {
    final m = _seen(id);
    final mine = m.organiser == _me;
    return MeMeeting(
      id: m.id,
      title: m.draft.title,
      startsAt: m.draft.startsAt,
      endsAt: m.draft.endsAt,
      place: m.draft.place,
      link: m.draft.link,
      note: m.draft.note,
      cancelled: m.cancelled,
      revision: m.revision,
      mine: mine,
      organiser: _name(m.organiser),
      answer: mine ? null : m.guests[_me],
      guests: [
        for (final MapEntry(key: user, value: answer) in m.guests.entries)
          if (mine || user != _me) MeMeetingPerson(id: mine ? user : '', name: _name(user), answer: answer),
      ],
    );
  }

  @override
  Future<MeMeetingSaveAnswer> save(MeMeetingDraft draft) async {
    final allowed = {for (final p in _people()) p.id};
    final m = _meetings
        .where((m) => m.organiser == _me && (draft.id == null ? m.request == draft.requestId : m.id == draft.id))
        .firstOrNull;
    if (m == null && draft.id == null) {
      if (!allowed.containsAll(draft.guests)) throw StateError('this person cannot be invited');
      final asked = {for (final g in draft.guests) g: MeMeetingAnswer.pending};
      final made = _Meeting(id: 'demo-meeting-${_next++}', organiser: _me, draft: draft, guests: asked);
      _meetings.add(made);
      return made.saved(const []);
    }
    if (m == null || m.cancelled) throw StateError('no such meeting');
    final again = m.lastRequest == draft.requestId;
    // the save that stands came from this very request: whom it left out is left out still
    final leftOut = again ? m.leftOut : const <String>[];
    if (m.standsAs(draft, leftOut) && (again || allowed.containsAll(draft.guests))) return m.saved(leftOut);
    if (!again && draft.revision != m.revision) {
      throw PostgrestException(
        message: 'the meeting was changed meanwhile',
        code: DkCode.dk409,
        details: jsonEncode({'reason': 'changed_meanwhile', 'revision': m.revision}),
      );
    }
    final gone = {...draft.guests}.difference(allowed);
    if (!{...m.guests.keys, ...leftOut}.containsAll(gone)) throw StateError('this person cannot be invited');
    final moved =
        !m.draft.startsAt.isAtSameMomentAs(draft.startsAt) || !m.draft.endsAt.isAtSameMomentAs(draft.endsAt);
    final kept = {
      for (final g in draft.guests)
        if (!gone.contains(g)) g: moved ? MeMeetingAnswer.pending : (m.guests[g] ?? MeMeetingAnswer.pending),
    };
    m
      ..draft = draft
      ..lastRequest = draft.requestId
      ..leftOut = [...gone]
      ..revision += 1
      ..guests.clear()
      ..guests.addAll(kept);
    return m.saved(m.leftOut);
  }

  @override
  Future<void> cancel(String id) async =>
      _meetings.firstWhere((m) => m.id == id && m.organiser == _me).cancelled = true;

  @override
  Future<void> answer(String id, MeMeetingAnswer answer) async {
    final m = _seen(id);
    // a meeting called off is only declined: it then leaves the guest's calendar
    if ((m.cancelled && answer != MeMeetingAnswer.declined) || !m.guests.containsKey(_me)) {
      throw StateError('no such meeting');
    }
    m.guests[_me] = answer;
  }

  /// The persona's meetings in [from]..[to], as its calendar shows them (a declined one is not): [state] is
  /// `cancelled`, `organiser` or the persona's answer.
  Iterable<({String id, String title, DateTime startsAt, DateTime endsAt, String state})> calendarMeetings(
    DateTime from,
    DateTime to,
  ) sync* {
    for (final m in _meetings) {
      final mine = m.organiser == _me;
      final answer = m.guests[_me];
      if (!mine && (answer == null || answer == MeMeetingAnswer.declined)) continue;
      if (!m.draft.startsAt.isBefore(to) || !m.draft.endsAt.isAfter(from)) continue;
      yield (
        id: m.id,
        title: m.draft.title,
        startsAt: m.draft.startsAt,
        endsAt: m.draft.endsAt,
        state: m.cancelled ? 'cancelled' : (mine ? 'organiser' : answer!.wire),
      );
    }
  }
}
