// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo/features/events/domain/event_decision.dart';
import 'package:deskilo/features/events/domain/event_repository.dart';
import 'package:deskilo/features/events/domain/request_waits_from_json.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import '../../codes/sole_decision_kind.dart';
import 'demo_request_waits.dart';
import 'event_visibility.dart';
import 'fixture_clock.dart';

/// In-memory [EventRepository] mimicking respond_to_event semantics
/// (incl. the #130 quorum: an accept below required_count stays pending).
class FakeEventRepository implements EventRepository {
  /// [_actor] — #1565: the signed-in member, READ on every call instead
  /// of held in a field. Demo passes its fixture's active member, so a
  /// decision taken as Chiara is recorded as Chiara's; the suite's own
  /// tests keep assigning [respondingMemberId].
  ///
  /// [workspaceId] is the space whose requests this repository files
  /// (#3293: Leipzig's used to file them under the main space's id, so a
  /// write-off asked in Leipzig never reached Leipzig's feed). [clock] is
  /// the instant a request or a decision is stamped with, the session's
  /// own in the Demo. [decider] is the signed-in member as the space
  /// knows them: when set, [respond] refuses a decision the server's
  /// respond_to_event refuses ([WorkspaceEvent.isDecidedBy]).
  FakeEventRepository({
    this._actor,
    this.workspaceId = 'ws-1',
    DateTime Function()? clock,
    this.decider,
    this.viewerPermissions,
  }) : _clock = clock ?? (() => kTestNow);

  final String Function()? _actor;
  final String workspaceId;
  final DateTime Function() _clock;

  /// The space's clock, for the commands that file an event (#3304).
  DateTime now() => _clock();
  Member? Function()? decider;

  /// The signed-in member's effective permissions in this space, which
  /// decide which other members' events they read (#3293).
  Set<WorkspacePermission> Function()? viewerPermissions;

  /// The people of this space with the rights they hold now: who can decide
  /// a request is read from them. None for the suite's own tests, where
  /// nobody is alone and no request names whom it waits for.
  List<DemoPerson> Function()? people;

  /// Whether the space keeps purchases, whose bills people decide.
  bool Function()? purchasesOn;

  final events = <WorkspaceEvent>[];
  final decisions = <EventDecision>[];

  /// #3291 — what the space's other stores do once an event is decided,
  /// the effects respond_to_event applies (0101); none for the suite.
  Future<void> Function(WorkspaceEvent decided, {required bool accepted})? onDecided;

  /// What the space's other stores drop when a request is taken back.
  void Function(WorkspaceEvent withdrawn)? onWithdrawn;
  final policies = <ValidationPolicy>[];

  String _responding = 'member-1';

  /// Whose decision [respond] records — the signed-in viewer's member id.
  String get respondingMemberId => _actor?.call() ?? _responding;

  set respondingMemberId(String memberId) {
    assert(
      _actor == null,
      'this repository follows the session actor (#1565); setting the '
      'responder by hand would be ignored. Move the persona instead.',
    );
    _responding = memberId;
  }

  /// Files the entry of a decision [actorId] took alone on what is their own, decided when it is written, as the server
  /// records it (record_sole_decision).
  void recordSoleDecision(String actorId, Map<String, Object?> payload) => events.add(
    WorkspaceEvent(
      id: 'sole-${events.length + 1}',
      workspaceId: workspaceId,
      type: EventType.soleDecision,
      action: EventAction.created,
      actorMemberId: actorId,
      subjectMemberId: actorId,
      payload: payload,
      status: EventStatus.applied,
      createdAt: now(),
    ),
  );

  var _nextDecisionId = 1;

  /// #4017 — the Demo's failure switch for this read: while on, the events
  /// cannot be read, as when the server does not answer, so a walk can show
  /// what the person sees then.
  bool failReads = false;

  @override
  Future<List<WorkspaceEvent>> fetchEvents(
    String workspaceId, {
    int limit = 100,
  }) async {
    if (failReads) throw StateError('the events could not be read');
    return events
        .where((e) => e.workspaceId == workspaceId && _mayRead(e))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// #3293 — events_select (0216): a type the member's permissions read
  /// in this space, their own event as its actor or subject, or a validator
  /// its rule names ([demoReadsEvent]). Somebody who is not an active member
  /// of the space reads none of it.
  bool _mayRead(WorkspaceEvent e, {bool ownCounts = true}) {
    if (decider == null) return true;
    final me = decider!();
    if (me == null) return false;
    return demoReadsEvent(
      me,
      viewerPermissions?.call() ?? const {},
      e,
      policyFor(e.type.dbName, policies),
      ownCounts: ownCounts,
    );
  }

  @override
  Future<void> respond(String eventId, {required bool accept}) async {
    final i = events.indexWhere((e) => e.id == eventId);
    if (i < 0) throw StateError('unknown event');
    final event = events[i];
    if (event.status != EventStatus.pending) {
      throw const PostgrestException(message: 'already decided', code: DkCode.dkd01);
    }
    if (decisions.any(
      (d) => d.eventId == eventId && d.memberId == respondingMemberId,
    )) {
      throw const PostgrestException(message: 'you already decided this event', code: DkCode.dkd01);
    }
    final me = decider?.call();
    // #4146 (0804) — as respond_to_event: a decision needs the right to read
    // the event; the owner always decides; a request to join is read as its
    // reviewer, never by being its member.
    if (decider != null &&
        me != null &&
        !me.isOwner &&
        !_mayRead(event, ownCounts: event.type != EventType.memberJoin)) {
      throw const PostgrestException(
        message: 'you are not an eligible validator for this event',
        code: DkCode.dkn01,
      );
    }
    // the owner who is the only one able to decide does so, recorded once
    final alone = me != null && _rules.alone(event, me.id);
    if (decider != null &&
        (me == null ||
            !event.isDecidedBy(
              me,
              policy: policyFor(event.type.dbName, policies),
              alone: alone,
            ))) {
      // #3293 — as respond_to_event: the actor, a member outside the
      // rule's scope and a former member never decide.
      throw const PostgrestException(
        message: 'not allowed to decide this event',
        code: PgCode.insufficientPrivilege,
      );
    }
    decisions.add(
      EventDecision(
        id: 'dec-${_nextDecisionId++}',
        eventId: eventId,
        memberId: respondingMemberId,
        accept: accept,
        decidedBySystem: false,
        decidedAt: _clock(),
      ),
    );
    if (alone) _recordAlone(event, accept: accept);
    if (!accept) {
      events[i] = event.copyWith(
        status: EventStatus.rejected,
        decidedAt: _clock(),
      );
      await onDecided?.call(events[i], accepted: false);
      return;
    }
    final required = policyFor(event.type.dbName, policies).requiredCount;
    final accepts =
        decisions.where((d) => d.eventId == eventId && d.accept).length;
    if (accepts >= required) {
      events[i] = event.copyWith(
        status: EventStatus.confirmed,
        decidedAt: _clock(),
      );
      await onDecided?.call(events[i], accepted: true);
    }
  }

  /// Files the entry of [event], which the owner who asked decided alone. The
  /// amount is said only where everybody who reads such entries may read that
  /// kind of request.
  void _recordAlone(WorkspaceEvent event, {required bool accept}) {
    final amountIsRead = eventTypeViewPermissions(
      event.type.dbName,
    ).containsAll(eventTypeViewPermissions(EventType.soleDecision.dbName));
    recordSoleDecision(event.actorMemberId, {
      'what': (accept ? SoleDecisionKind.requestAccepted : SoleDecisionKind.requestDeclined).wire,
      'event_id': event.id,
      'event_type': event.type.dbName,
      if (amountIsRead) 'amount_cents': ?event.payloadAmountMinor,
    });
  }

  DemoRequestRules get _rules =>
      DemoRequestRules(people: people?.call() ?? const [], policies: policies, decisions: decisions);

  /// The signed-in member among the space's [people]; null when they are not
  /// an active one.
  DemoPerson? get _reader => people
      ?.call()
      .where((p) => p.member.id == respondingMemberId && p.member.status == MemberStatus.active)
      .firstOrNull;

  /// The request each withdrawal was asked for, by its request id.
  final _withdrawals = <String, String>{};

  /// As withdraw_event_v1: by whoever asked, for the kinds taken back here,
  /// while nobody decided it; a repeated request answers its first answer.
  @override
  Future<void> withdraw(
    String workspaceId,
    String eventId, {
    required String requestId,
  }) async {
    final i = events.indexWhere((e) => e.id == eventId && e.workspaceId == workspaceId);
    if (i < 0 || events[i].actorMemberId != respondingMemberId) {
      throw _refused(DkCode.dkn01, 'a request is withdrawn by whoever asked', {'reason': 'event'});
    }
    final event = events[i];
    if (!demoWithdrawable(event)) {
      throw _refused(DkCode.dkn01, 'this kind of request is not withdrawn here', {'reason': 'kind'});
    }
    final asked = _withdrawals[requestId];
    if (asked == eventId) return;
    if (asked != null) throw _refused(DkCode.dkg30, 'this request id was already used for a different request');
    if (event.status != EventStatus.pending && event.status != EventStatus.withdrawn) {
      throw _refused(DkCode.dkd01, 'already decided', {'status': event.status.name});
    }
    _withdrawals[requestId] = eventId;
    if (event.status == EventStatus.withdrawn) return;
    events[i] = event.copyWith(
      status: EventStatus.withdrawn,
      decidedAt: _clock(),
      payload: {...event.payload, 'withdrawn_by': respondingMemberId},
    );
    onWithdrawn?.call(events[i]);
  }

  static PostgrestException _refused(String code, String message, [Map<String, Object?>? details]) =>
      PostgrestException(message: message, code: code, details: details == null ? null : jsonEncode(details));

  /// As decision_waits_v1: the waiting requests the signed-in member reads,
  /// and who else decides the bills when they do.
  @override
  Future<DecisionOverview> fetchDecisionOverview(String workspaceId) async {
    if (failReads) throw StateError('what waits could not be read');
    final me = _reader;
    if (me == null) return const DecisionOverview();
    final rules = _rules;
    return DecisionOverview(
      requests: {
        for (final e in events)
          if (e.workspaceId == workspaceId && e.isPending && _mayRead(e)) e.id: rules.waits(e, me),
      },
      bills: purchasesOn?.call() ?? false ? rules.bills(me) : null,
    );
  }

  @override
  Future<WorkspaceEvent?> fetchEvent(String eventId) async =>
      events.where((e) => e.id == eventId && _mayRead(e)).firstOrNull;

  @override
  Future<Map<String, List<EventDecision>>> fetchDecisions(
    String workspaceId,
    List<String> eventIds,
  ) async {
    // #3293 — the decisions of the events the caller reads in this space.
    final readable = {
      for (final e in events)
        if (e.workspaceId == workspaceId && eventIds.contains(e.id) && _mayRead(e))
          e.id,
    };
    final grouped = <String, List<EventDecision>>{};
    for (final decision in decisions) {
      if (!eventIds.contains(decision.eventId)) continue;
      if (decider != null && !readable.contains(decision.eventId)) continue;
      grouped.putIfAbsent(decision.eventId, () => []).add(decision);
    }
    return grouped;
  }

  @override
  Future<List<ValidationPolicy>> fetchValidationPolicies(
    String workspaceId,
  ) async =>
      policies.where((p) => p.workspaceId == workspaceId).toList();

  var _nextEventId = 1;

  @override
  Future<String> requestInvoiceWriteoff(
    String invoiceId, {
    String reason = '',
  }) async {
    final event = WorkspaceEvent(
      id: 'writeoff-${_nextEventId++}',
      workspaceId: workspaceId,
      type: EventType.invoiceWriteoff,
      action: EventAction.submitted,
      actorMemberId: respondingMemberId,
      subjectMemberId: respondingMemberId,
      payload: {'invoice_id': invoiceId, 'reason': reason},
      status: EventStatus.pending,
      createdAt: _clock(),
    );
    events.add(event);
    return event.id;
  }

  /// #881 — the requests made, for assertions.
  final List<({String memberId, PaymentTerms terms, String reason})>
      paymentTermsRequests = [];

  @override
  Future<String> requestPaymentTermsChange(
    String memberId, {
    required PaymentTerms terms,
    String reason = '',
  }) async {
    paymentTermsRequests.add((memberId: memberId, terms: terms, reason: reason));
    for (var i = 0; i < events.length; i++) {
      final e = events[i];
      if (e.type == EventType.paymentTermsChange &&
          e.status == EventStatus.pending &&
          e.subjectMemberId == memberId) {
        events[i] = e.copyWith(status: EventStatus.expired);
      }
    }
    final event = WorkspaceEvent(
      id: 'ev-terms-${events.length + 1}',
      workspaceId: workspaceId,
      type: EventType.paymentTermsChange,
      action: EventAction.submitted,
      actorMemberId: respondingMemberId,
      subjectMemberId: memberId,
      payload: {
        'member_id': memberId,
        'after': terms.toJson(),
        'inherit': terms.isEmpty,
        'reason': reason,
      },
      status: EventStatus.pending,
      createdAt: _clock(),
    );
    events.add(event);
    return event.id;
  }

  @override
  Future<String> requestReservationDeletion(
    String reservationId, {
    String reason = '',
  }) async {
    // Mirrors request_reservation_deletion (0097, supersede 0111): a
    // pending self-initiated 'reservation_delete' event that validators
    // decide; a re-request EXPIRES the previous pending one.
    for (var i = 0; i < events.length; i++) {
      final e = events[i];
      if (e.type == EventType.reservationDelete &&
          e.status == EventStatus.pending &&
          e.payload['reservation_id'] == reservationId) {
        events[i] = e.copyWith(status: EventStatus.expired);
      }
    }
    final event = WorkspaceEvent(
      id: 'resdel-${_nextEventId++}',
      workspaceId: workspaceId,
      type: EventType.reservationDelete,
      action: EventAction.submitted,
      actorMemberId: respondingMemberId,
      subjectMemberId: respondingMemberId,
      payload: {
        'reservation_id': reservationId,
        'starts_at': _clock().toIso8601String(),
        'was_checked_in': true,
        'reason': reason,
      },
      status: EventStatus.pending,
      createdAt: _clock(),
    );
    events.add(event);
    return event.id;
  }

  @override
  Future<String> requestQuotaExtension(
    String workspaceId, {
    required String period,
    required int halfDays,
  }) async {
    // Mirrors request_quota_extension (0031): a pending self-initiated
    // 'quota' event that validators decide.
    final event = WorkspaceEvent(
      id: 'quota-${_nextEventId++}',
      workspaceId: workspaceId,
      type: EventType.quota,
      action: EventAction.submitted,
      actorMemberId: respondingMemberId,
      subjectMemberId: respondingMemberId,
      payload: {'period': period, 'half_days': halfDays},
      status: EventStatus.pending,
      createdAt: _clock(),
    );
    events.add(event);
    return event.id;
  }

  @override
  Future<void> upsertValidationPolicy(ValidationPolicy policy) async {
    final i = policies.indexWhere(
      (p) =>
          p.workspaceId == policy.workspaceId &&
          p.eventType == policy.eventType,
    );
    if (i >= 0) {
      policies[i] = policy;
    } else {
      policies.add(policy);
    }
  }
}
