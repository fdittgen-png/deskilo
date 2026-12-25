// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4352 -- the practitioners' engagements kept in memory (the Demo's, and the tests'), under the rules the server applies
// (1184): two engagements of one kind never overlap, an employee names a member of the business and a contractor or a
// supplied practitioner one of its suppliers ([members] and [suppliers] answer which are the business's), an engagement
// is ended by its id and never deleted, and a change is kept whole or not at all. The reader answers the member to
// whoever reads the pay and the supplier to whoever manages the purchases ([pay], [purchases]).
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/practitioner_engagements.dart';
import '../domain/session_resources.dart' show PractitionerHours;

class InMemoryPractitionerEngagements implements PractitionerEngagementReader {
  InMemoryPractitionerEngagements({
    Map<String, List<PractitionerEngagement>> engagements = const {},
    this.members,
    this.suppliers,
    this.pay = true,
    this.purchases = true,
  }) : _engagements = {
         for (final e in engagements.entries) e.key: [...e.value],
       };

  /// The members of a business by id (null: any member is the business's).
  final Set<String> Function(String workspaceId)? members;

  /// The suppliers of a business, id to name (null: any supplier is the business's, named by its id).
  final Map<String, String> Function(String workspaceId)? suppliers;

  /// Whether the reader holds the pay right, and the purchases right.
  final bool pay;
  final bool purchases;

  final Map<String, List<PractitionerEngagement>> _engagements;

  /// Every engagement of [workspaceId], as it stands now.
  List<PractitionerEngagement> held(String workspaceId) => [...?_engagements[workspaceId]];
  int _next = 0;

  static PostgrestException _refused(String detail, String message) =>
      PostgrestException(message: message, code: DkCode.dko01, details: detail);

  @override
  Future<List<PractitionerEngagement>> engagements(
    String workspaceId,
    String practitionerId,
  ) async {
    final mine =
        [
          for (final e
              in _engagements[workspaceId] ?? const <PractitionerEngagement>[])
            if (e.practitionerId == practitionerId) e,
        ]..sort(
          (a, b) => (a.validFrom ?? DateTime(0)).compareTo(
            b.validFrom ?? DateTime(0),
          ),
        );
    return [
      for (final e in mine)
        PractitionerEngagement(
          id: e.id,
          practitionerId: e.practitionerId,
          kind: e.kind,
          validFrom: e.validFrom,
          validUntil: e.validUntil,
          memberId: pay ? e.memberId : null,
          employed: pay && e.memberId != null ? (e.employed ?? true) : null,
          supplierId: purchases ? e.supplierId : null,
          supplierName: purchases && e.supplierId != null
              ? (suppliers?.call(workspaceId)[e.supplierId] ?? e.supplierName)
              : null,
          serviceIds: e.serviceIds,
          roomIds: e.roomIds,
          hours: e.hours,
        ),
    ];
  }

  /// Applies [changes] to [practitionerId]'s engagements, as the practitioner's save does (1184): the ends first, then the
  /// additions, each checked; nothing is kept when one is refused. An engagement added covers only services in [given],
  /// the services the practitioner gives after the save (null: any); an engagement is given only [rooms], those in use
  /// (null: any), beside the ones it has.
  void apply(
    String workspaceId,
    String practitionerId,
    EngagementChanges changes, {
    Set<String>? given,
    Set<String>? rooms,
  }) {
    if (changes.isEmpty) return;
    final all = [...?_engagements[workspaceId]];
    for (final MapEntry(key: id, value: until) in changes.ended.entries) {
      final at = all.indexWhere(
        (e) => e.id == id && e.practitionerId == practitionerId,
      );
      if (at < 0) {
        throw _refused(
          'engagement_unknown',
          'not an engagement of this practitioner',
        );
      }
      final e = all[at];
      if (e.validFrom != null && !until.isAfter(e.validFrom!)) {
        throw _refused(
          'engagement_dates',
          'an engagement ends after it starts',
        );
      }
      all[at] = _with(e, validUntil: until);
    }
    _place(all, practitionerId, changes.placed, rooms: rooms);
    for (final d in changes.added) {
      final mine = [
        for (final e in all)
          if (e.practitionerId == practitionerId) e,
      ];
      switch (engagementProblem(d, held: mine)) {
        case EngagementProblem.linkMissing:
          throw _refused(
            'engagement_link',
            'an employee is linked to a member, a contractor or a supplied practitioner to a supplier',
          );
        case EngagementProblem.endNotAfterStart:
          throw _refused(
            'engagement_dates',
            'an engagement ends after it starts',
          );
        case EngagementProblem.overlap:
          throw _refused(
            'engagement_overlap',
            'the engagement overlaps another of the same kind',
          );
        case null:
      }
      if (d.kind.namesMember &&
          members != null &&
          !members!(workspaceId).contains(d.memberId)) {
        throw _refused(
          'member_not_employee',
          'This person is not an employee of this business',
        );
      }
      if (d.kind.namesSupplier &&
          suppliers != null &&
          !suppliers!(workspaceId).containsKey(d.supplierId)) {
        throw _refused(
          'supplier_elsewhere',
          'This supplier belongs to another business',
        );
      }
      if (given != null && !given.containsAll(d.serviceIds)) {
        throw _refused('practitioner_service', 'the practitioner gives this service');
      }
      _checkPlace(EngagementPlaceChange(roomIds: d.place.roomIds, hours: d.place.hours), rooms: rooms);
      all.add(
        PractitionerEngagement(
          id: '$workspaceId-engagement-${_next++}',
          practitionerId: practitionerId,
          kind: d.kind,
          validFrom: d.validFrom,
          validUntil: d.validUntil,
          memberId: d.kind.namesMember ? d.memberId : null,
          supplierId: d.kind.namesSupplier ? d.supplierId : null,
          serviceIds: d.serviceIds,
          roomIds: d.place.roomIds,
          hours: d.place.hours,
        ),
      );
    }
    _engagements[workspaceId] = all;
  }

  static PractitionerEngagement _with(
    PractitionerEngagement e, {
    DateTime? validUntil,
    EngagementPlaceChange place = const EngagementPlaceChange(),
  }) => PractitionerEngagement(
    id: e.id,
    practitionerId: e.practitionerId,
    kind: e.kind,
    validFrom: e.validFrom,
    validUntil: validUntil ?? e.validUntil,
    memberId: e.memberId,
    employed: e.employed,
    supplierId: e.supplierId,
    supplierName: e.supplierName,
    serviceIds: e.serviceIds,
    roomIds: place.roomIds ?? e.roomIds,
    hours: place.hours ?? e.hours,
  );

  /// Gives the engagements of [practitionerId] in [all] the rooms and the hours [placed] names.
  static void _place(
    List<PractitionerEngagement> all,
    String practitionerId,
    Map<String, EngagementPlaceChange> placed, {
    Set<String>? rooms,
  }) {
    for (final MapEntry(key: id, value: place) in placed.entries) {
      final at = all.indexWhere((e) => e.id == id && e.practitionerId == practitionerId);
      if (at < 0) throw _refused('engagement_unknown', 'not an engagement of this practitioner');
      _checkPlace(place, held: all[at].roomIds, rooms: rooms);
      all[at] = _with(all[at], place: place);
    }
  }

  /// Refuses a room that is not among [rooms] nor [held] already, and hours that meet or end before they start.
  static void _checkPlace(EngagementPlaceChange place, {Set<String> held = const {}, Set<String>? rooms}) {
    if (rooms != null && !{...rooms, ...held}.containsAll(place.roomIds ?? const <String>{})) {
      throw _refused('engagement_rooms', 'a room of an engagement is one of this business');
    }
    if (PractitionerHours.weeklyProblems(place.hours ?? const []).isNotEmpty) {
      throw _refused('engagement_hours', 'the hours of an engagement do not meet');
    }
  }
}
