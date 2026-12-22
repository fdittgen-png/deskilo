// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Room reservations kept in memory (the Demo's, and the tests'), under the rules the server applies that a fake can hold:
// who reserves for whom, the rules of the rooms for whoever does not manage the services, a room taken by a reservation or
// a class, half-open and with nothing beside it moved; a move and a cancelling refused while people are booked inside;
// the same request answered again unchanged; and a hold read whole only by whom it is for and by a manager.
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../../../core/settings/setting_defaults.g.dart';
import '../../../core/text/collation.dart';
import '../domain/session_resources.dart';
import '../domain/session_room_reservations.dart';

/// Who asks: whether they manage the services, hold the right to reserve, and which practitioner they are.
typedef RoomCaller = ({bool manages, bool reserves, String? practitionerId});

/// A class or an appointment on a room's day, and how many people are booked in it.
typedef RoomClass = ({String roomId, DateTime startsAt, DateTime endsAt, bool appointment, int people});

/// The rules a practitioner reserves by, those of the product unless given.
class RoomReserveRules {
  const RoomReserveRules({
    this.ownWork = SettingDefaults.sessionsRoomReserveOwnWork,
    this.fromMinute = SettingDefaults.sessionsRoomReserveFromMinute,
    this.untilMinute = SettingDefaults.sessionsRoomReserveUntilMinute,
    this.aheadDays = SettingDefaults.sessionsRoomReserveAheadDays,
    this.noticeMinutes = SettingDefaults.sessionsRoomReserveNoticeMinutes,
    this.minMinutes = SettingDefaults.sessionsRoomReserveMinMinutes,
    this.maxMinutes = SettingDefaults.sessionsRoomReserveMaxMinutes,
    this.cancelHours = SettingDefaults.sessionsRoomReserveCancelHours,
    this.approval = SettingDefaults.sessionsRoomReserveApproval,
  });

  final bool ownWork;
  final int fromMinute, untilMinute, aheadDays, noticeMinutes, minMinutes, maxMinutes, cancelHours;

  /// `none`, `own_work` or `always`, as the setting is written.
  final String approval;

  bool _waits(RoomPurpose purpose) =>
      approval == 'always' || (approval == 'own_work' && purpose == RoomPurpose.ownWork);
}

/// The longest reservation, and the longest block, whatever the rules say (session_room_reservations's own limits).
const _longest = Duration(hours: Duration.hoursPerDay);
const _longestBlock = Duration(days: 31);

/// One reservation as the store keeps it.
typedef KeptRoomReservation = ({String workspaceId, String roomId, RoomHoldDetails details});

/// What is kept, whoever asks: the reservations, the answer to each request already answered with what it asked, the
/// businesses already opened, and the number of the last reservation made.
class RoomReservationStore {
  final List<KeptRoomReservation> kept = [];
  final Map<String, ({String asked, RoomReservationAnswer answer})> answers = {};
  final Set<String> opened = {};
  int next = 0;
}

/// Room reservations in memory, under the server's rules as far as a fake can hold them.
class InMemorySessionRoomReservations implements SessionRoomReservationPort {
  InMemorySessionRoomReservations({
    required this._rooms,
    required this._caller,
    required this._now,
    required this._wall,
    this._practitioners,
    this._rules,
    this._classes,
    this._seed,
    this._cancelsLate,
    RoomReservationStore? store,
  }) : store = store ?? RoomReservationStore();

  final Future<List<SessionRoom>> Function(String workspaceId) _rooms;
  final RoomCaller Function(String workspaceId) _caller;
  final DateTime Function() _now;

  /// The wall time of the business at an instant: its hours are the ones a refusal names.
  final DateTime Function(DateTime instant) _wall;

  /// The practitioners' names, by id.
  final Future<Map<String, String>> Function(String workspaceId)? _practitioners;

  /// The rules of a room; the product's when not given.
  final RoomReserveRules Function(String roomId)? _rules;

  /// The classes and appointments given in the business's rooms between two instants.
  final Future<List<RoomClass>> Function(String workspaceId, DateTime from, DateTime to)? _classes;

  /// What a business starts with, asked for the first time that business is opened; nothing when not given.
  final Iterable<KeptRoomReservation> Function(String workspaceId)? _seed;

  /// Whether a practitioner gives a reservation up after its deadline, because it is hired and costs a share then; nobody
  /// does when not given.
  final bool Function(KeptRoomReservation held)? _cancelsLate;

  /// What is kept. Given to another one asked by somebody else, what one person makes the other sees as far as they may.
  final RoomReservationStore store;

  List<KeptRoomReservation> get _kept => store.kept;
  Map<String, ({String asked, RoomReservationAnswer answer})> get _answers => store.answers;

  static PostgrestException _refused(String reason, [Map<String, Object?> values = const {}]) => PostgrestException(
    message: 'refused',
    code: DkCode.dko17,
    details: jsonEncode({'reason': reason, ...values}),
  );

  static const _notAllowed = PostgrestException(message: 'not allowed', code: DkCode.dkn01);

  /// The caller, refused when they may not reserve.
  RoomCaller _reserving(String workspaceId) {
    final caller = _caller(workspaceId);
    if (!caller.manages && !caller.reserves) throw _notAllowed;
    return caller;
  }

  Iterable<KeptRoomReservation> _live(String workspaceId) {
    if (store.opened.add(workspaceId)) _kept.addAll(_seed?.call(workspaceId) ?? const []);
    return _kept.where((k) => k.workspaceId == workspaceId && k.details.state != RoomReservationState.cancelled);
  }

  @override
  Future<List<RoomHold>> holds(String workspaceId, {required DateTime from, required DateTime to}) async {
    final caller = _caller(workspaceId);
    final names = {for (final r in await _rooms(workspaceId)) r.id: r.name};
    return [
      for (final (:roomId, :details, workspaceId: _) in _live(workspaceId))
        if (details.startsAt.isBefore(to) && details.endsAt.isAfter(from))
          if (caller.practitionerId != null && details.practitionerId == caller.practitionerId case final mine)
            RoomHold(
              roomId: roomId,
              room: names[roomId] ?? '',
              heldFrom: details.startsAt,
              heldUntil: details.endsAt,
              mine: mine,
              // whoever may only see the room is told neither whom it is for nor what for
              details: mine || caller.manages ? details : null,
            ),
    ];
  }

  @override
  Future<RoomReserveOptions> options(String workspaceId) async {
    final caller = _reserving(workspaceId);
    return RoomReserveOptions(forAnyone: caller.manages, practitionerId: caller.practitionerId);
  }

  @override
  Future<List<RoomAvailability>> rooms(RoomCheck check) async {
    final caller = _reserving(check.workspaceId);
    final moved = check.movingId == null ? null : _of(check.workspaceId, check.movingId!, caller);
    final purpose = moved?.details.purpose ?? check.purpose;
    _purposeOf(caller, purpose, moving: moved != null);
    _times(purpose, check.from, check.to);
    final answers = <RoomAvailability>[];
    for (final room in await _rooms(check.workspaceId)) {
      if (room.retired && room.id != moved?.roomId) continue;
      final refusal = _ruledOut(caller, room.id, purpose, check.from, check.to) ??
          await _taken(check.workspaceId, room.id, check.from, check.to, except: check.movingId);
      answers.add(RoomAvailability(
        roomId: room.id,
        name: room.name,
        waits: refusal == null && _waits(caller, room.id, purpose, moved: moved),
        refusal: refusal == null ? null : '${refusal.details}',
      ));
    }
    return answers..sort((a, b) => compareNames(a.name, b.name));
  }

  @override
  Future<RoomReservationAnswer> reserve(
    String workspaceId, {
    required String requestId,
    required RoomReserveRequest request,
  }) async {
    final caller = _reserving(workspaceId);
    if (_answered(requestId, request.intent) case final answer?) return answer;
    final purpose = request.purpose;
    _purposeOf(caller, purpose);
    final practitioner = purpose == RoomPurpose.notBookable ? null : request.practitionerId ?? caller.practitionerId;
    if (purpose != RoomPurpose.notBookable) {
      if (practitioner == null || (!caller.manages && practitioner != caller.practitionerId)) throw _refused('not_own');
    }
    _times(purpose, request.startsAt, request.endsAt);
    await _allowed(workspaceId, caller, request.roomId, purpose, (from: request.startsAt, to: request.endsAt));
    final waits = _waits(caller, request.roomId, purpose);
    final names = await _practitioners?.call(workspaceId) ?? const <String, String>{};
    return _keep(workspaceId, requestId, request.intent, request.roomId, RoomHoldDetails(
      reservationId: 'room-reservation-${++store.next}',
      state: waits ? RoomReservationState.requested : RoomReservationState.reserved,
      purpose: purpose,
      startsAt: request.startsAt,
      endsAt: request.endsAt,
      practitionerId: practitioner,
      practitioner: names[practitioner] ?? '',
      note: request.note.trim(),
      madeBy: _actor(caller, practitioner),
    ));
  }

  @override
  Future<RoomReservationAnswer> move(
    String workspaceId, {
    required String requestId,
    required String reservationId,
    required String roomId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    final caller = _reserving(workspaceId);
    final asked = 'move|$reservationId|$roomId|$startsAt|$endsAt';
    if (_answered(requestId, asked) case final answer?) return answer;
    final held = _of(workspaceId, reservationId, caller);
    final purpose = held.details.purpose!;
    await _release(workspaceId, held, caller);
    _times(purpose, startsAt, endsAt);
    await _allowed(workspaceId, caller, roomId, purpose, (from: startsAt, to: endsAt), except: reservationId);
    final waits = _waits(caller, roomId, purpose, moved: held);
    return _keep(workspaceId, requestId, asked, roomId, _with(
      held.details,
      waits ? RoomReservationState.requested : RoomReservationState.reserved,
      startsAt: startsAt,
      endsAt: endsAt,
      movedBy: _actor(caller, held.details.practitionerId),
    ));
  }

  /// Who acts: the practitioner [practitionerId] themselves, or somebody for the business.
  static RoomActor _actor(RoomCaller caller, String? practitionerId) =>
      RoomActor(name: '', business: practitionerId == null || caller.practitionerId != practitionerId);

  @override
  Future<RoomReservationAnswer> cancel(
    String workspaceId, {
    required String requestId,
    required String reservationId,
  }) async {
    final caller = _caller(workspaceId);
    if (_answered(requestId, 'cancel|$reservationId') case final answer?) return answer;
    final held = _of(workspaceId, reservationId, caller);
    await _release(workspaceId, held, caller, late: _cancelsLate?.call(held) ?? false);
    return _keep(workspaceId, requestId, 'cancel|$reservationId', held.roomId,
        _with(held.details, RoomReservationState.cancelled));
  }

  @override
  Future<RoomReservationAnswer?> outcome(String workspaceId, String requestId) async => _answers[requestId]?.answer;

  /// The answer already given to [requestId]; refused when it asked for something else.
  RoomReservationAnswer? _answered(String requestId, String asked) {
    final before = _answers[requestId];
    if (before != null && before.asked != asked) {
      throw const PostgrestException(message: 'the request id is used', code: DkCode.dko10);
    }
    return before?.answer;
  }

  /// [details] kept as they now stand, and the answer to [requestId].
  RoomReservationAnswer _keep(String workspaceId, String requestId, String asked, String roomId, RoomHoldDetails details) {
    _kept
      ..removeWhere((k) => k.details.reservationId == details.reservationId)
      ..add((workspaceId: workspaceId, roomId: roomId, details: details));
    final answer = RoomReservationAnswer(
      reservationId: details.reservationId,
      state: details.state,
      startsAt: details.startsAt,
      endsAt: details.endsAt,
    );
    _answers[requestId] = (asked: asked, answer: answer);
    return answer;
  }

  static RoomHoldDetails _with(
    RoomHoldDetails d,
    RoomReservationState state, {
    DateTime? startsAt,
    DateTime? endsAt,
    RoomActor? movedBy,
  }) =>
      RoomHoldDetails(
        reservationId: d.reservationId,
        state: state,
        purpose: d.purpose,
        startsAt: startsAt ?? d.startsAt,
        endsAt: endsAt ?? d.endsAt,
        practitionerId: d.practitionerId,
        practitioner: d.practitioner,
        note: d.note,
        madeBy: d.madeBy,
        movedBy: movedBy ?? d.movedBy,
      );

  /// The reservation [id], when it is the caller's or they manage the services; else it is unknown to them.
  KeptRoomReservation _of(String workspaceId, String id, RoomCaller caller) {
    _live(workspaceId); // opens the business
    final held = _kept.where((k) => k.workspaceId == workspaceId && k.details.reservationId == id).firstOrNull;
    final own = caller.practitionerId != null && held?.details.practitionerId == caller.practitionerId;
    if (held == null || !(own || caller.manages)) throw _refused('unknown');
    return held;
  }

  static void _purposeOf(RoomCaller caller, RoomPurpose purpose, {bool moving = false}) {
    if (moving || caller.manages) return;
    if (purpose == RoomPurpose.notBookable) throw _refused('purpose');
    if (caller.practitionerId == null) throw _refused('not_own');
  }

  static void _times(RoomPurpose purpose, DateTime from, DateTime to) {
    final most = purpose == RoomPurpose.notBookable ? _longestBlock : _longest;
    if (!from.isBefore(to) || to.difference(from) > most) throw _refused('times');
  }

  /// Refused when a rule keeps [caller] off [roomId] then, or when something takes it.
  Future<void> _allowed(
    String workspaceId,
    RoomCaller caller,
    String roomId,
    RoomPurpose purpose,
    ({DateTime from, DateTime to}) span, {
    String? except,
  }) async {
    final refusal = _ruledOut(caller, roomId, purpose, span.from, span.to) ??
        await _taken(workspaceId, roomId, span.from, span.to, except: except);
    if (refusal != null) throw refusal;
  }

  /// Whether a reservation of [caller] waits for an approval: by the rules, or because it still did when a manager
  /// moved it ([moved]).
  bool _waits(RoomCaller caller, String roomId, RoomPurpose purpose, {KeptRoomReservation? moved}) => caller.manages
      ? moved?.details.state == RoomReservationState.requested
      : (_rules?.call(roomId) ?? const RoomReserveRules())._waits(purpose);

  /// The rule that keeps a caller it binds off [roomId]; null when none does.
  PostgrestException? _ruledOut(RoomCaller caller, String roomId, RoomPurpose purpose, DateTime from, DateTime to) {
    final now = _now();
    if (!(caller.manages ? to : from).isAfter(now)) return _refused('past');
    if (caller.manages) return null;
    final rules = _rules?.call(roomId) ?? const RoomReserveRules();
    if (purpose == RoomPurpose.ownWork) {
      if (!rules.ownWork) return _refused('own_work_closed');
      final start = _wall(from), end = _wall(to);
      final midnight = DateTime.utc(start.year, start.month, start.day);
      int minuteOf(DateTime wall) =>
          DateTime.utc(wall.year, wall.month, wall.day, wall.hour, wall.minute).difference(midnight).inMinutes;
      if (minuteOf(start) < rules.fromMinute || minuteOf(end) > rules.untilMinute) {
        return _refused('hours', {'from': _clock(rules.fromMinute), 'until': _clock(rules.untilMinute)});
      }
    }
    if (from.isBefore(now.add(Duration(minutes: rules.noticeMinutes)))) {
      return _refused('too_late', {'minutes': rules.noticeMinutes});
    }
    if (from.isAfter(now.add(Duration(days: rules.aheadDays)))) return _refused('too_early', {'days': rules.aheadDays});
    final minutes = to.difference(from).inMinutes;
    if (minutes < rules.minMinutes) return _refused('too_short', {'minutes': rules.minMinutes});
    if (minutes > rules.maxMinutes) return _refused('too_long', {'minutes': rules.maxMinutes});
    return null;
  }

  static String _clock(int minute) =>
      '${'${minute ~/ 60}'.padLeft(2, '0')}:${'${minute % 60}'.padLeft(2, '0')}';

  String _wallClock(DateTime instant) => _clock(_wall(instant).hour * 60 + _wall(instant).minute);

  /// The first thing that takes [roomId] then, as a refusal; null when it is free.
  Future<PostgrestException?> _taken(String workspaceId, String roomId, DateTime from, DateTime to, {String? except}) async {
    bool meets(DateTime start, DateTime end) => start.isBefore(to) && end.isAfter(from);
    final takers = [
      for (final k in _live(workspaceId))
        if (k.roomId == roomId && k.details.reservationId != except && meets(k.details.startsAt, k.details.endsAt))
          (by: 'reservation', from: k.details.startsAt, until: k.details.endsAt),
      for (final c in await _classes?.call(workspaceId, from, to) ?? const <RoomClass>[])
        if (c.roomId == roomId && meets(c.startsAt, c.endsAt))
          (by: c.appointment ? 'appointment' : 'class', from: c.startsAt, until: c.endsAt),
    ]..sort((a, b) => a.from.compareTo(b.from));
    if (takers.firstOrNull case final first?) {
      return _refused('room_taken', {'by': first.by, 'from': _wallClock(first.from), 'until': _wallClock(first.until)});
    }
    return null;
  }

  /// Refused when [held] can no longer be given up: over, too late for its practitioner, or with people booked inside.
  Future<void> _release(String workspaceId, KeptRoomReservation held, RoomCaller caller, {bool late = false}) async {
    final d = held.details;
    if (d.state == RoomReservationState.cancelled) throw _refused('not_live');
    final now = _now();
    if (!d.endsAt.isAfter(now)) throw _refused('over');
    final hours = (_rules?.call(held.roomId) ?? const RoomReserveRules()).cancelHours;
    // one that still waits for its approval is moved or withdrawn at any time
    if (!caller.manages &&
        !(late && d.startsAt.isAfter(now)) &&
        d.state == RoomReservationState.reserved &&
        now.isAfter(d.startsAt.subtract(Duration(hours: hours)))) {
      throw _refused('cancel_closed', {'hours': hours});
    }
    var people = 0;
    for (final c in await _classes?.call(workspaceId, d.startsAt, d.endsAt) ?? const <RoomClass>[]) {
      if (c.roomId == held.roomId && c.startsAt.isBefore(d.endsAt) && c.endsAt.isAfter(d.startsAt)) people += c.people;
    }
    if (people > 0) throw _refused('people_booked', {'people': people});
  }
}
