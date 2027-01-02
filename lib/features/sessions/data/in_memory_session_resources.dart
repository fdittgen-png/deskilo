// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the rooms and practitioners kept in memory (the Demo's, and the tests'), under the rules the server
// applies (1065): a name is required and an active room's is kept once (case-folded); a practitioner gives only services offered
// as sessions ([offered] answers what the server reads on `services`); nothing is deleted.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/places/plan_places.dart';
import '../../../core/text/collation.dart';
import '../domain/session_resources.dart';
import 'in_memory_practitioner_engagements.dart';

class InMemorySessionResources implements SessionResourceRepository {
  /// [offered] says whether a service of a business is offered as a session (what the server reads on `services`); [rooms]
  /// and [practitioners] are those each business starts with (the Demo's), by business.
  InMemorySessionResources({
    required this.offered,
    Map<String, List<SessionRoom>> rooms = const {},
    Map<String, List<SessionPractitioner>> practitioners = const {},
    this.clashes,
    this.engagements,
    this.activeMembers,
    this.serviceKinds,
    this.plan,
  }) : _rooms = {for (final e in rooms.entries) e.key: [...e.value]},
       _practitioners = {for (final e in practitioners.entries) e.key: [...e.value]};

  final Future<bool> Function(String workspaceId, String serviceId) offered;

  /// #4719 -- the bookings that meet a room's classes (the server reads them over its bookings and classes); none when null.
  final List<RoomPlaceClash> Function(String workspaceId, SessionRoom room)? clashes;

  /// The plan of the business a room's place is judged by, as the server does; not judged when null.
  final Future<PlanPlaces> Function()? plan;

  /// #4352 -- where the practitioners' engagements are kept; the save applies the sheet's changes there, whole or not at all.
  final InMemoryPractitionerEngagements? engagements;

  /// The ids of the active members of a business, whom a practitioner may be linked to; null: anybody.
  final Future<Set<String>> Function(String workspaceId)? activeMembers;

  /// The kinds of rooms the services of a business are written with: they are in its list too.
  final Future<Iterable<String>> Function(String workspaceId)? serviceKinds;

  /// The kinds that joined the list of a business, kept when no room has one any more.
  final Map<String, List<String>> _kinds = {};
  final Map<String, List<SessionRoom>> _rooms;
  final Map<String, List<SessionPractitioner>> _practitioners;
  int _next = 0;

  PostgrestException _refused(String detail) =>
      PostgrestException(message: 'session model: $detail', code: DkCode.dko01, details: detail);

  PostgrestException _changed(String detail) => PostgrestException(message: 'changed since it was read', code: DkCode.dko05, details: detail);

  // a room is a meeting room, a table, a room or a floor of its own business
  PostgrestException _placeRefused(String detail) =>
      PostgrestException(message: 'the place of a room', code: DkCode.dko01, details: detail);

  // a constraint of the table: a name required, within its bounds
  PostgrestException _check(String what) => PostgrestException(message: 'check: $what', code: PgCode.checkViolation, details: what);

  @override
  Future<List<SessionRoom>> rooms(String workspaceId) async =>
      [...(_rooms[workspaceId] ?? const [])]..sort((a, b) => compareNames(a.name, b.name));

  @override
  Future<List<String>> roomKinds(String workspaceId) async {
    final kinds = _kinds.putIfAbsent(workspaceId, () => []);
    for (final name in [
      for (final r in _rooms[workspaceId] ?? const <SessionRoom>[]) r.kind,
      ...?await serviceKinds?.call(workspaceId),
    ]) {
      _join(kinds, name);
    }
    return [...kinds]..sort(compareNames);
  }

  /// The spelling [kinds] has of [name], which joins them when it is a new one; '' stays ''.
  static String _join(List<String> kinds, String name) {
    final asked = name.trim();
    if (asked.isEmpty) return '';
    final listed = kinds.where((k) => k.toLowerCase() == asked.toLowerCase()).firstOrNull;
    if (listed == null) kinds.add(asked);
    return listed ?? asked;
  }

  /// The kind [name] as the list of the business writes it; a kind it lacks joins it, as the server's rule does.
  Future<String> listedKind(String workspaceId, String name) async {
    await roomKinds(workspaceId);
    return _join(_kinds[workspaceId]!, name);
  }

  @override
  Future<SessionRoom> saveRoom(String workspaceId, RoomDraft draft, {String? id, int? expectedRevision}) async {
    final (:name, :kind, :capacity, :place) = draft;
    final all = _rooms.putIfAbsent(workspaceId, () => []);
    final held = id == null ? null : all.where((r) => r.id == id).firstOrNull;
    // #4801 -- a change over another revision than the one held is refused, as the server's (DKO05)
    if (held != null && expectedRevision != null && held.revision != expectedRevision) throw _changed('room_changed');
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > SessionResourceLimits.nameMaxLength) throw _check('name');
    if (capacity < 1 || capacity > SessionResourceLimits.maxCapacity) throw _check('capacity');
    if (all.any((r) => !r.retired && r.id != id && r.name.trim().toLowerCase() == trimmed.toLowerCase())) {
      throw const PostgrestException(message: 'session_rooms_active_name', code: PgCode.uniqueViolation, details: 'name_taken');
    }
    if (place != null && place != held?.place && plan != null) {
      final at = (await plan!())[place];
      if (at == null) throw _placeRefused('place_unknown');
      if (!mayHoldClasses(at)) throw _placeRefused('place_seat');
    }
    final listed = await listedKind(workspaceId, kind);
    final room = SessionRoom(
      id: id ?? '$workspaceId-room-${_next++}',
      name: trimmed,
      kind: listed,
      capacity: capacity,
      place: place,
      revision: (held?.revision ?? 0) + 1,
    );
    final at = id == null ? -1 : all.indexWhere((r) => r.id == id);
    if (at >= 0) {
      all[at] = room;
    } else {
      all.add(room);
    }
    return room;
  }

  @override
  Future<List<RoomPlaceClash>> roomPlaceClashes(String workspaceId, String roomId) async {
    final room = (_rooms[workspaceId] ?? const <SessionRoom>[]).where((r) => r.id == roomId).firstOrNull;
    if (room?.place == null) return const [];
    return [...?clashes?.call(workspaceId, room!)]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  @override
  Future<void> setRoomRetired(String workspaceId, String id, {required DateTime? retiredAt}) async {
    final all = _rooms[workspaceId] ?? [];
    final at = all.indexWhere((r) => r.id == id);
    if (at < 0) return;
    final r = all[at];
    all[at] = SessionRoom(id: r.id, name: r.name, kind: r.kind, capacity: r.capacity, retired: retiredAt != null, place: r.place, revision: r.revision + 1);
  }

  @override
  Future<List<SessionPractitioner>> practitioners(String workspaceId) async =>
      [...(_practitioners[workspaceId] ?? const [])]..sort((a, b) => compareNames(a.displayName, b.displayName));

  @override
  Future<List<PractitionerTimes>> practitionerTimes(String workspaceId) async => [
    for (final practitioner in _practitioners[workspaceId] ?? const <SessionPractitioner>[])
      if (practitioner.hours.isNotEmpty || practitioner.exceptions.isNotEmpty) practitioner.times,
  ];

  /// The rooms of [workspaceId] an engagement may be given.
  Set<String> _roomsInUse(String workspaceId) => {
    for (final r in _rooms[workspaceId] ?? const <SessionRoom>[])
      if (!r.retired) r.id,
  };

  @override
  Future<String> savePractitioner(String workspaceId, PractitionerDraft draft, {String? id, int? expectedRevision}) async {
    final name = draft.displayName.trim();
    if (name.isEmpty || name.length > SessionResourceLimits.nameMaxLength) throw _check('display_name');
    if (draft.publicLines.length > SessionResourceLimits.publicLinesMaxLength) throw _check('public_lines');
    if (draft.travelMinutes case final minutes? when minutes < 0 || minutes > SessionResourceLimits.travelMinutesMax) {
      throw _check('travel_minutes');
    }
    for (final s in draft.serviceIds) {
      if (!await offered(workspaceId, s)) throw _refused('service_not_offered');
    }
    // the table's check: a span starts before it ends (1065)
    if (draft.hours.any((h) => h.startMinute >= h.endMinute) ||
        draft.exceptions.any((e) => e.startMinute >= e.endMinute)) {
      throw _check('hours');
    }
    final all = _practitioners.putIfAbsent(workspaceId, () => []);
    final at = id == null ? -1 : all.indexWhere((p) => p.id == id);
    final before = at >= 0 ? all[at] : null;
    if (before != null && expectedRevision != null && before.revision != expectedRevision) throw _changed('practitioner_changed');
    final savedId = id ?? '$workspaceId-practitioner-${_next++}';
    // #4352 -- refused before anything is kept, as the server's one transaction
    engagements?.apply(
      workspaceId,
      savedId,
      draft.engagements,
      given: draft.serviceIds,
      rooms: _roomsInUse(workspaceId),
    );
    final saved = SessionPractitioner(
      id: savedId,
      displayName: name,
      publicLines: draft.publicLines.trim(),
      // what the page shows changed: the consent is withdrawn (1065)
      publicConsent: before != null && before.publicConsent && before.displayName == name &&
          before.publicLines == draft.publicLines.trim(),
      linkedToMember: before?.linkedToMember ?? false,
      memberId: before?.memberId,
      serviceIds: {...draft.serviceIds},
      hours: PractitionerHours.sortedWeekly(draft.hours),
      exceptions: PractitionerHours.sortedExceptions(draft.exceptions),
      travelMinutes: draft.travelMinutes ?? before?.travelMinutes ?? 0,
      revision: (before?.revision ?? 0) + 1,
    );
    if (at >= 0) {
      all[at] = saved;
    } else {
      all.add(saved);
    }
    return savedId;
  }

  /// Keeps the agreement of [id], as the server does for the person themselves.
  @override
  Future<void> agreeToBeNamed(String workspaceId, String id) async {
    final all = _practitioners[workspaceId] ?? [];
    final at = all.indexWhere((p) => p.id == id);
    if (at < 0) return;
    all[at] = all[at].kept(publicConsent: true);
  }

  /// Refuses what the server refuses: a change since it was read, a member who is not active, one who is another
  /// practitioner's, and an account for a retired practitioner, whose link may only be taken back.
  @override
  Future<PractitionerAccount> setPractitionerAccount(String workspaceId, String id,
      {required String? memberId, required int expectedRevision}) async {
    final active = memberId == null ? null : await activeMembers?.call(workspaceId);
    final all = _practitioners[workspaceId] ?? [];
    final at = all.indexWhere((p) => p.id == id);
    if (at < 0 || all[at].retired && memberId != null) throw _refused('practitioner_unknown');
    final held = all[at];
    if (held.revision != expectedRevision) throw _changed('practitioner_changed');
    if (held.memberId == memberId) return (memberId: memberId, revision: held.revision);
    if (active != null && !active.contains(memberId)) throw _refused('account_unknown');
    if (memberId != null && all.any((p) => p.id != id && p.memberId == memberId)) throw _refused('account_taken');
    // the new person has not agreed to anything yet
    all[at] = held.kept(publicConsent: false, account: (memberId: memberId));
    return (memberId: memberId, revision: all[at].revision);
  }

  @override
  Future<void> setPractitionerRetired(String workspaceId, String id, {required DateTime? retiredAt}) async {
    final all = _practitioners[workspaceId] ?? [];
    final at = all.indexWhere((p) => p.id == id);
    if (at < 0) return;
    all[at] = all[at].kept(retired: retiredAt != null);
  }

  /// The practitioners of [workspaceId] as they are now: what is answered brings them back.
  void Function() keptPractitioners(String workspaceId) {
    final held = [...?_practitioners[workspaceId]];
    return () => _practitioners[workspaceId] = held;
  }

  /// The practitioner in use who is linked to the member [memberId]; null when there is none.
  String? practitionerIdOf(String workspaceId, String memberId) =>
      _practitioners[workspaceId]?.where((p) => !p.retired && p.memberId == memberId).firstOrNull?.id;

  /// Makes the member [memberId] a practitioner under [name], linked to them and without a consent, and answers the id.
  String addPractitionerOf(String workspaceId, {required String? memberId, required String name}) {
    final id = '$workspaceId-practitioner-${_next++}';
    _practitioners.putIfAbsent(workspaceId, () => []).add(
      SessionPractitioner(id: id, displayName: name, memberId: memberId, linkedToMember: memberId != null),
    );
    return id;
  }

  /// Has the practitioner [id] give [serviceId] from now on, beside what they gave before; false when there is no such one.
  bool givesService(String workspaceId, String id, String serviceId) {
    final all = _practitioners[workspaceId] ?? [];
    final at = all.indexWhere((p) => p.id == id);
    if (at < 0) return false;
    if (!all[at].serviceIds.contains(serviceId)) all[at] = all[at].kept(serviceIds: {...all[at].serviceIds, serviceId});
    return true;
  }
}

/// A practitioner after one change, everything else as it was, one revision on.
extension on SessionPractitioner {
  /// [account] is the member they are linked to from now on, null inside it for none.
  SessionPractitioner kept({bool? publicConsent, bool? retired, Set<String>? serviceIds, ({String? memberId})? account}) => SessionPractitioner(
    id: id,
    displayName: displayName,
    publicLines: publicLines,
    publicConsent: publicConsent ?? this.publicConsent,
    linkedToMember: account == null ? linkedToMember : account.memberId != null,
    memberId: account == null ? memberId : account.memberId,
    serviceIds: serviceIds ?? this.serviceIds,
    hours: hours,
    exceptions: exceptions,
    travelMinutes: travelMinutes,
    retired: retired ?? this.retired,
    revision: revision + 1,
  );
}
