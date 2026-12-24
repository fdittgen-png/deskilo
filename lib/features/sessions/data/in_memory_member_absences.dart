// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The absences in memory, for the Demo and the tests, by the server's rules: who learns what, which change an absence
// still takes, one answer for each request id. The reason is kept apart and only [kind] ever tells it.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../../../core/time/calendar_days.dart';
import '../domain/absence_refusal.dart';
import '../domain/member_absences.dart';

/// Who asks, and what they may do in the business.
typedef AbsenceReader = ({String memberId, bool manages, bool plans, bool decides});

/// The absences of one business in memory.
class InMemoryMemberAbsences implements MemberAbsencePort {
  InMemoryMemberAbsences({
    required this.now,
    required this.reader,
    this.personOf = _noName,
    this.practitionerOf = _noPractitioner,
    this.sessionsOf = _noSessions,
    this.middayOf = _noMidday,
  });

  final DateTime Function() now;

  /// Whoever uses the app.
  final AbsenceReader Function() reader;

  /// The name of a member.
  final String Function(String memberId) personOf;

  /// Who a member is to the classes.
  final String? Function(String memberId) practitionerOf;

  /// The sessions a member leads that touch a time, still to come.
  final Future<List<TouchedSession>> Function(String memberId, DateTime from, DateTime? to) sessionsOf;

  /// The middle of a member's own hours on a day; null when they do not work then.
  final DateTime? Function(String memberId, DateTime day) middayOf;

  static String _noName(String _) => '';
  static String? _noPractitioner(String _) => null;
  static Future<List<TouchedSession>> _noSessions(String _, DateTime _, DateTime? _) async => const [];
  static DateTime? _noMidday(String _, DateTime _) => null;

  final List<MemberAbsence> _kept = [];
  final Map<String, AbsenceKind> _kinds = {};
  final Map<String, ({String digest, MemberAbsence answer})> _answers = {};

  /// The absences whose reason was asked for, in that order, a refused question included.
  final List<String> kindsRead = [];

  /// How often the list was read.
  int listReads = 0;

  static Never _refuse(AbsenceRefusal reason) => throw PostgrestException(
    message: 'refused',
    code: DkCode.dko19,
    details: '{"reason": "${reason.wire}"}',
  );

  /// The first answer of [requestId], or what [act] does now. Another request under the same id is refused.
  MemberAbsence _once(String requestId, String digest, MemberAbsence Function() act) {
    if (_answers[requestId] case final done?) {
      if (done.digest != digest) throw const PostgrestException(message: 'refused', code: DkCode.dkg30);
      return done.answer;
    }
    final answer = act();
    _answers[requestId] = (digest: digest, answer: answer);
    return answer;
  }

  /// The person an act is for: the reader, or somebody else when the reader manages the members.
  String _personFor(String? memberId) {
    final me = reader();
    if (memberId == null || memberId == me.memberId) return me.memberId;
    if (!me.manages) _refuse(AbsenceRefusal.absent);
    return memberId;
  }

  /// The absence [id] the reader may change.
  MemberAbsence _changeable(String id) {
    final a = _kept.where((a) => a.id == id).firstOrNull;
    if (a == null || (a.memberId != reader().memberId && !reader().manages)) _refuse(AbsenceRefusal.absent);
    return a;
  }

  /// Keeps [a] in the place of the one with its id, or as a new one.
  MemberAbsence _keep(MemberAbsence a) {
    final at = _kept.indexWhere((k) => k.id == a.id);
    at < 0 ? _kept.add(a) : _kept[at] = a;
    return a;
  }

  /// [a] with what changed; what is not named here stays.
  MemberAbsence _changed(
    MemberAbsence a, {
    AbsenceState? state,
    ({DateTime at, DateTime day})? end,
    DateTime? reviewOn,
    DateTime? askedUntil,
    bool unanswered = false,
  }) => _keep(
    MemberAbsence(
      id: a.id,
      memberId: a.memberId,
      state: state ?? a.state,
      startsAt: a.startsAt,
      endsAt: end?.at ?? a.endsAt,
      firstDay: a.firstDay,
      lastDay: end?.day ?? a.lastDay,
      reviewOn: reviewOn,
      askedUntil: askedUntil,
      unanswered: unanswered,
    ),
  );

  @override
  Future<MemberAbsence> request(String workspaceId, {required String requestId, required AbsenceWish wish}) async {
    final AbsenceWish(:kind, :first, :last, :part) = wish;
    final person = _personFor(wish.memberId);
    return _once(requestId, 'ask|$person|${wish.key}', () {
      if (part != AbsencePart.day && absenceDay(first) != absenceDay(last)) _refuse(AbsenceRefusal.part);
      if (last.isBefore(first)) _refuse(AbsenceRefusal.dates);
      var from = DateTime(first.year, first.month, first.day);
      var to = addCalendarDays(DateTime(last.year, last.month, last.day), 1);
      if (part != AbsencePart.day) {
        final middle = middayOf(person, first);
        if (middle == null) _refuse(AbsenceRefusal.noHours);
        part == AbsencePart.morning ? to = middle : from = middle;
      }
      if (!to.isAfter(now())) _refuse(AbsenceRefusal.past);
      final id = 'absence-$requestId';
      _kinds[id] = kind;
      return _keep(
        MemberAbsence(
          id: id,
          memberId: person,
          state: AbsenceState.requested,
          startsAt: from,
          endsAt: to,
          firstDay: first,
          lastDay: last,
        ),
      );
    });
  }

  @override
  Future<MemberAbsence> report(
    String workspaceId, {
    required String requestId,
    required AbsenceKind kind,
    String? memberId,
  }) async {
    final person = _personFor(memberId);
    return _once(requestId, 'report|$person|${kind.wire}', () {
      final today = DateTime(now().year, now().month, now().day);
      final id = 'absence-$requestId';
      _kinds[id] = kind;
      return _keep(
        MemberAbsence(
          id: id,
          memberId: person,
          state: AbsenceState.inForce,
          startsAt: now(),
          firstDay: today,
          reviewOn: addCalendarDays(today, 1),
        ),
      );
    });
  }

  @override
  Future<MemberAbsence> extend(
    String workspaceId, {
    required String requestId,
    required String absenceId,
    required DateTime until,
  }) async {
    final a = _changeable(absenceId);
    return _once(requestId, 'extend|$absenceId|${absenceDay(until)}', () {
      switch (a.state) {
        case AbsenceState.inForce:
          if (!until.isAfter(now())) _refuse(AbsenceRefusal.earlier);
          return _changed(a, reviewOn: until);
        case AbsenceState.approved when !a.overAt(now()):
          if (!addCalendarDays(until, 1).isAfter(a.endsAt!)) _refuse(AbsenceRefusal.earlier);
          if (a.askedUntil != null) _refuse(AbsenceRefusal.asked);
          return _changed(a, askedUntil: until);
        case AbsenceState.approved || AbsenceState.ended:
          _refuse(AbsenceRefusal.over);
        case _:
          _refuse(AbsenceRefusal.settled);
      }
    });
  }

  @override
  Future<MemberAbsence> comeBack(String workspaceId, {required String requestId, required String absenceId}) async {
    final a = _changeable(absenceId);
    return _once(requestId, 'return|$absenceId', () {
      if (!a.takesTime && a.state != AbsenceState.ended) _refuse(AbsenceRefusal.settled);
      if (a.startsAt.isAfter(now())) _refuse(AbsenceRefusal.notBegun);
      if (a.overAt(now())) _refuse(AbsenceRefusal.over);
      return _changed(a, state: AbsenceState.ended, end: (at: now(), day: DateTime(now().year, now().month, now().day)));
    });
  }

  @override
  Future<MemberAbsence> withdraw(String workspaceId, {required String requestId, required String absenceId}) async {
    final a = _changeable(absenceId);
    return _once(requestId, 'withdraw|$absenceId', () {
      if (a.withdrawableAt(now()) || a.state == AbsenceState.withdrawn) return _changed(a, state: AbsenceState.withdrawn);
      _refuse(a.takesTime ? AbsenceRefusal.begun : AbsenceRefusal.settled);
    });
  }

  /// Answers what waits: the absence, or the further days asked for.
  void decide(String absenceId, {required bool approve}) => _answer(absenceId, approve: approve);

  /// Lets the time to answer run out: nobody said yes, and nobody said no.
  void letLapse(String absenceId) => _answer(absenceId, approve: false, unanswered: true);

  /// Settles the open question of [absenceId].
  void _answer(String absenceId, {required bool approve, bool unanswered = false}) {
    final a = _kept.firstWhere((a) => a.id == absenceId);
    if (a.askedUntil case final until?) {
      _changed(a, end: approve ? (at: addCalendarDays(until, 1), day: until) : null);
    } else {
      _changed(a, state: approve ? AbsenceState.approved : AbsenceState.declined, unanswered: unanswered);
    }
  }

  /// What the reader may know of [a]: all but the reason, the interval alone, or nothing.
  MemberAbsence? _shown(MemberAbsence a) {
    final me = reader();
    final mine = a.memberId == me.memberId;
    final whole = mine || me.manages || me.decides;
    if (!whole && !(me.plans && (a.takesTime || a.state == AbsenceState.ended))) return null;
    return MemberAbsence(
      id: a.id,
      memberId: a.memberId,
      practitionerId: practitionerOf(a.memberId),
      person: personOf(a.memberId),
      state: whole ? a.state : AbsenceState.away,
      startsAt: a.startsAt,
      endsAt: a.endsAt,
      firstDay: whole ? a.firstDay : null,
      lastDay: whole ? a.lastDay : null,
      reviewOn: whole ? a.reviewOn : null,
      askedUntil: whole ? a.askedUntil : null,
      unanswered: whole && a.unanswered,
      mine: mine,
    );
  }

  @override
  Future<List<MemberAbsence>> absences(String workspaceId, {required DateTime from, required DateTime to}) async {
    listReads++;
    return [
      for (final a in _kept)
        if (!a.firstDay!.isAfter(to) && !(a.lastDay?.isBefore(from) ?? false)) ?_shown(a),
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  @override
  Future<List<TouchedSession>> sessions(String workspaceId, {required String absenceId}) async {
    final a = _kept.where((a) => a.id == absenceId).firstOrNull;
    final shown = a == null ? null : _shown(a);
    if (a == null || shown == null) _refuse(AbsenceRefusal.absent);
    if (!a.takesTime && a.state != AbsenceState.requested) return const [];
    // the days only asked for are shown to whoever may know of them
    final until = shown.askedUntil;
    return sessionsOf(a.memberId, a.startsAt, until == null ? a.endsAt : addCalendarDays(until, 1));
  }

  @override
  Future<AbsenceKind> kind(String workspaceId, {required String absenceId}) async {
    kindsRead.add(absenceId);
    final a = _kept.where((a) => a.id == absenceId).firstOrNull;
    if (a == null || (a.memberId != reader().memberId && !reader().decides)) _refuse(AbsenceRefusal.absent);
    return _kinds[absenceId]!;
  }
}
