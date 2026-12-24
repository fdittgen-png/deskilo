// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a class put on the timetable in one write needs beside its entries, for a business held in memory: the class itself,
// the person filling in the form as its teacher, and everybody who teaches it giving it from then on. The counterpart of
// session_first_class_v1, with its refusals, in the order it makes them.
import 'dart:convert' show jsonEncode;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show SupplyClass, VatRate;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../money/domain/commercial_terms_repository.dart';
import '../../money/domain/service_item.dart';
import '../domain/first_class.dart';
import '../domain/session_leaders.dart';
import '../domain/session_resources.dart' show SessionResourceLimits;
import 'in_memory_session_resources.dart';

/// Whoever writes the class: their member, the name of their account, and whether they may write it (the right to the
/// services, with the sessions on).
typedef FirstClassCaller = ({String? memberId, String name, bool allowed});

/// What a first class was given: its service, the practitioner the caller is where the class names them, and [undo], which
/// takes back all that was made for it.
typedef FirstClassParts = ({String serviceId, String? me, void Function() undo});

/// Makes what a first class still lacks.
class InMemoryFirstClass {
  const InMemoryFirstClass({
    required this.terms,
    required this.vatRates,
    required this.dropService,
    required this.resources,
    required this.caller,
  });

  /// The services of the business.
  final CommercialTermsRepository terms;
  final Iterable<VatRate> Function() vatRates;

  /// Takes a service made here back out of the catalogue.
  final void Function(String serviceId) dropService;
  final InMemorySessionResources resources;
  final Future<FirstClassCaller> Function() caller;

  /// Refuses whoever may not write it, and a class without its days: read before the request is looked up.
  Future<void> judge(FirstClass draft) async {
    if (!(await caller()).allowed) {
      throw const PostgrestException(message: 'the timetable is written by whoever manages the services', code: DkCode.dkn01);
    }
    if (draft.weekdays.isEmpty || draft.weekdays.any((day) => day < DateTime.monday || day > DateTime.sunday)) {
      throw _refused('weekdays_malformed');
    }
  }

  /// The class and the teachers [draft] needs; a refusal leaves nothing of them.
  Future<FirstClassParts> make(String workspaceId, FirstClass draft) async {
    final restorePeople = resources.keptPractitioners(workspaceId);
    String? madeService;
    void undo() {
      restorePeople();
      if (madeService case final id?) dropService(id);
    }

    try {
      final made = draft.made;
      final serviceId = made == null ? draft.entry.serviceId : madeService = await _createService(workspaceId, made);
      final named = [SessionLeader(draft.entry.practitionerId), ...?draft.entry.leaders];
      final me = named.any((l) => l.practitionerId == callerAsTeacher) ? await _caller(workspaceId) : null;
      await _judgeService(workspaceId, serviceId);
      for (final leader in named) {
        if (leader.role != LeaderRole.teacher) continue;
        final id = leader.practitionerId == callerAsTeacher ? me! : leader.practitionerId;
        if (!resources.givesService(workspaceId, id, serviceId)) throw _refused('practitioner_unknown');
      }
      await _judgeRoom(workspaceId, draft);
      return (serviceId: serviceId, me: me, undo: undo);
    } on Object {
      undo();
      rethrow;
    }
  }

  /// Creates [made] as a class given on site, and answers its id.
  Future<String> _createService(String workspaceId, NewClass made) async {
    final fields = made.fields, vatRateId = fields['vat_rate_id'] as String? ?? '';
    if (made.name.trim().isEmpty) {
      throw const PostgrestException(message: 'a service needs a name', code: PgCode.invalidParameterValue);
    }
    if (vatRateId.isNotEmpty && !vatRates().any((rate) => rate.id == vatRateId && rate.active)) {
      throw PostgrestException(
        message: 'the VAT rate is not one of this business',
        code: DkCode.dkg11,
        details: jsonEncode({'field': 'vat_rate_id', 'reason': 'vat_rate_unknown'}),
      );
    }
    final service = await terms.createService(
      workspaceId,
      name: made.name.trim(),
      priceCents: made.priceMinor,
      vatRateId: vatRateId,
      supplyClass: SupplyClass.values.firstWhere((c) => c.wire == fields['supply_class'], orElse: () => SupplyClass.property),
      details: ServiceDetails(
        description: fields['description'] as String? ?? '',
        durationMinutes: fields['duration_minutes'] as int?,
        categoryId: fields['category_id'] as String? ?? '',
        isPublic: fields['is_public'] as bool? ?? false,
      ),
    );
    await terms.updateService(
      service.id,
      ServiceChange(
        session: ServiceSessionFacts(
          offeredAs: ServiceOffer.klass,
          usualCapacity: made.places,
          delivery: ServiceDelivery.onSite,
        ),
      ),
    );
    return service.id;
  }

  /// The practitioner the caller is: the one linked to their member, or a new one under the name of their account.
  Future<String> _caller(String workspaceId) async {
    final (:memberId, :name, allowed: _) = await caller();
    final known = (await resources.practitioners(workspaceId))
        .where((p) => !p.retired && p.memberId != null && p.memberId == memberId)
        .firstOrNull;
    if (known != null) return known.id;
    final given = name.trim();
    if (given.isEmpty) throw _refused('practitioner_name_missing');
    final short = given.length > SessionResourceLimits.nameMaxLength
        ? given.substring(0, SessionResourceLimits.nameMaxLength).trim()
        : given;
    return resources.addPractitionerOf(workspaceId, memberId: memberId, name: short);
  }

  /// Refuses a service that is not offered as a class or a course.
  Future<void> _judgeService(String workspaceId, String serviceId) async {
    final service = (await terms.fetchServices(workspaceId, includeInactive: true)).where((s) => s.id == serviceId).firstOrNull;
    switch (service?.session.offeredAs) {
      case null:
        throw _refused('service_not_offered');
      case ServiceOffer.appointment:
        throw _refused('appointment_not_timetabled');
      case _:
    }
  }

  /// Refuses a room that is not of the business, or holds fewer people than the class has places.
  Future<void> _judgeRoom(String workspaceId, FirstClass draft) async {
    final roomId = draft.entry.roomId;
    if (roomId == null) return;
    final room = (await resources.rooms(workspaceId)).where((r) => r.id == roomId).firstOrNull;
    if (room == null) {
      throw const PostgrestException(message: 'the room is not one of this business', code: PgCode.foreignKeyViolation);
    }
    if (draft.entry.capacity > room.capacity) throw _refused('room_too_small', hint: '${room.capacity}');
  }

  /// A refusal of the class, by the reason the server names.
  PostgrestException _refused(String detail, {String? hint}) =>
      PostgrestException(message: 'first class: $detail', code: DkCode.dko01, details: detail, hint: hint);
}
