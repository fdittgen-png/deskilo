// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo/features/events/domain/event_decision.dart';
import 'package:deskilo/features/events/domain/event_repository.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import '../../codes/sole_decision_kind.dart';
import '../../text/text_limits.dart';
import 'demo_answered_requests.dart';
import 'demo_workspace_domain.dart';
import 'event_visibility.dart';
import 'fixture_clock.dart';

/// A confirmed expense as the VAT return reads it.
typedef DemoConfirmedExpense = ({String id, DateTime decidedAt, Map<String, Object?> payload});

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
  List<DemoSpacePerson> Function()? people;

  /// Whether the space keeps purchases, whose bills people decide.
  bool Function()? purchasesOn;

  /// Whether the business deducts the VAT of its purchases; null (a test that wires none) reads as yes.
  bool Function()? inputVatOn;

  /// Refuses while a function of the business is off; the Demo wires it, a test that wires none has every function.
  void Function(WorkspaceFeature feature)? requireFunction;

  final events = <WorkspaceEvent>[];
  final decisions = <EventDecision>[];

  /// The requests for more half days, by the id each was sent under.
  final _quotaRequests = DemoAnsweredRequests<String>();

  /// #3291 — what the space's other stores do once an event is decided,
  /// the effects respond_to_event applies (0101); none for the suite.
  Future<void> Function(WorkspaceEvent decided, {required bool accepted})? onDecided;

  /// Asked before a rejection is recorded: it throws the server's refusal when
  /// what the request holds cannot be undone, and the request keeps waiting.
  void Function(WorkspaceEvent request)? beforeRejecting;

  /// Asked before the decision that confirms a request is recorded: it throws the server's refusal when what it asks for
  /// can no longer be done, and the request keeps waiting.
  void Function(WorkspaceEvent request)? beforeConfirming;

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

  /// Whether the business is on its test side now, which the history of a decision taken alone says.
  bool Function() testSide = () => false;

  /// Whether the business only ever was a test side: there its owner decides their own requests alone.
  bool Function() practises = () => false;

  /// Files the entry of a decision [actorId] took alone on what is their own, decided when it is written, as the server
  /// records it (record_sole_decision); [at] is another moment for the Demo's history.
  void recordSoleDecision(String actorId, Map<String, Object?> payload, {DateTime? at}) => events.add(
    WorkspaceEvent(
      id: 'sole-${events.length + 1}',
      workspaceId: workspaceId,
      type: EventType.soleDecision,
      action: EventAction.created,
      actorMemberId: actorId,
      subjectMemberId: actorId,
      payload: {...payload, if (testSide()) 'test_side': true},
      status: EventStatus.applied,
      createdAt: at ?? now(),
    ),
  );

  /// Files that the order [orderId], numbered [number] and once closed for [reason], is open again because [actorId] cancelled
  /// the [credit] note: an entry of its own beside the cancellation, applied when it is written.
  void recordOrderOpenAgain(
    String actorId, {
    required ({String id, String number, int totalCents}) credit,
    required ({String id, String number, String reason}) order,
  }) => events.add(
    WorkspaceEvent(
      id: 'order-open-${events.length + 1}',
      workspaceId: workspaceId,
      type: EventType.invoiceVoid,
      action: EventAction.created,
      actorMemberId: actorId,
      subjectMemberId: actorId,
      payload: {
        'invoice_id': credit.id,
        'number': credit.number,
        'amount_cents': credit.totalCents.abs(),
        'order_opened_again': {'order_id': order.id, 'number': order.number, 'reason': order.reason},
        if (testSide()) 'test_side': true,
      },
      status: EventStatus.applied,
      createdAt: now(),
    ),
  );

  /// The confirmed expenses with the moment each was decided.
  Iterable<DemoConfirmedExpense> confirmedExpenses() => [
    for (final e in events)
      if (e.type == EventType.expense && e.status == EventStatus.confirmed)
        if (e.decidedAt case final decided?) (id: e.id, decidedAt: decided, payload: e.payload),
  ];

  /// Files the entry that [actorId] stated the tax of a bill, applied when it is written; answers its id.
  String recordPurchaseTaxQualified(String actorId, Map<String, Object?> payload) {
    final id = 'tax-${events.length + 1}';
    events.add(
      WorkspaceEvent(
        id: id,
        workspaceId: workspaceId,
        type: EventType.purchaseTaxQualified,
        action: EventAction.created,
        actorMemberId: actorId,
        subjectMemberId: actorId,
        payload: payload,
        status: EventStatus.applied,
        createdAt: now(),
      ),
    );
    return id;
  }

  /// Files the entry that the credit note [actorId] applied ended the hold on its bill, applied when it is written.
  void recordPurchaseHoldEnded(String actorId, Map<String, Object?> payload) => events.add(
    WorkspaceEvent(
      id: 'hold-${events.length + 1}',
      workspaceId: workspaceId,
      type: EventType.purchaseHoldEnded,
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
  /// its rule names ([_readsEvent]). Somebody who is not an active member
  /// of the space reads none of it.
  bool _mayRead(WorkspaceEvent e, {bool ownCounts = true}) {
    if (decider == null) return true;
    final me = decider!();
    if (me == null) return false;
    return _readsEvent(
      me,
      viewerPermissions?.call() ?? const {},
      e,
      policyFor(e.type.dbName, policies),
      ownCounts: ownCounts,
    );
  }

  @override
  Future<void> respond(String eventId, {required bool accept}) async {
    final i = _at(eventId);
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
    final required = policyFor(event.type.dbName, policies).requiredCount;
    // where the owner decides alone on the test side, their yes is all their own request needs
    final confirms =
        accept &&
        (decisions.where((d) => d.eventId == eventId && d.accept).length + 1 >= required || (alone && practises()));
    if (!accept) beforeRejecting?.call(event);
    if (confirms) beforeConfirming?.call(event);
    _addDecision(eventId, respondingMemberId, accept: accept);
    if (alone) _recordAlone(event, accept: accept);
    if (!accept) {
      events[i] = _decidedAs(event, EventStatus.rejected);
      await onDecided?.call(events[i], accepted: false);
      return;
    }
    if (confirms) {
      events[i] = _decidedAs(event, EventStatus.confirmed);
      await onDecided?.call(events[i], accepted: true);
    }
  }

  /// Why [eventId] was declined, in the words of who declined it; null without any.
  String? declineReasonOf(String eventId) =>
      [for (final d in decisions) if (d.eventId == eventId) ?d.reason].lastOrNull;

  /// Declines [eventId] with [reason], as the server's decline_event_v1 does for a request of any kind.
  @override
  Future<void> decline(String eventId, String reason) async {
    final words = reason.trim();
    if (words.isEmpty) throw _refused(DkCode.dkg11, 'a decline says why', {'field': 'reason', 'reason': 'missing'});
    if (words.length > TextLimits.declineReason) {
      throw _refused(DkCode.dkg11, 'at most ${TextLimits.declineReason} characters', {
        'field': 'reason',
        'reason': 'too_long',
        'most': TextLimits.declineReason,
      });
    }
    await respond(eventId, accept: false);
    final own = decisions.lastIndexWhere((d) => d.eventId == eventId && !d.accept);
    decisions[own] = decisions[own].copyWith(reason: words);
  }

  /// Files the request for a decision on the time [entry] of a member on [project], now or at [filed], under [id] or the next
  /// one; its id. It says who, the project, the day, the length and the words, and neither a rate nor a customer.
  String fileProjectTime(
    String workspaceId,
    Map<String, Object?> project,
    Map<String, Object?> entry, {
    String? id,
    DateTime? filed,
  }) {
    final worker = entry['worker']! as String, request = id ?? 'member-time-${events.length + 1}';
    events.add(
      WorkspaceEvent(
        id: request,
        workspaceId: workspaceId,
        type: EventType.projectTime,
        action: EventAction.submitted,
        actorMemberId: worker,
        subjectMemberId: worker,
        payload: {
          'project_id': project['id'],
          'project': project['title'],
          'entry_id': entry['id'],
          'day': entry['day'],
          'minutes': entry['minutes'],
          'description': entry['label'],
        },
        status: EventStatus.pending,
        createdAt: filed ?? now(),
      ),
    );
    return request;
  }

  /// Puts on record that [memberId] decided the request filed last at [decided], before the visit began; declined with [reason].
  void seedDecision(String memberId, {required DateTime decided, String? reason}) {
    final eventId = events.last.id, accept = reason == null;
    events.last = events.last.copyWith(
      status: accept ? EventStatus.confirmed : EventStatus.rejected,
      decidedAt: decided,
    );
    decisions.add(
      EventDecision(
        id: 'decision-$eventId',
        eventId: eventId,
        memberId: memberId,
        accept: accept,
        decidedBySystem: false,
        decidedAt: decided,
        reason: reason,
      ),
    );
  }

  /// Tells [follow] how each request about a member's time ended, after the stores that follow the decisions already.
  void followProjectTime(void Function(String eventId, {required bool accepted}) follow) {
    final decided = onDecided, withdrawn = onWithdrawn;
    onDecided = (e, {required accepted}) async {
      await decided?.call(e, accepted: accepted);
      if (e.type == EventType.projectTime) follow(e.id, accepted: accepted);
    };
    onWithdrawn = (e) {
      withdrawn?.call(e);
      if (e.type == EventType.projectTime) follow(e.id, accepted: false);
    };
  }

  /// Puts the answer of [memberId] to [eventId] on record.
  void _addDecision(String eventId, String memberId, {required bool accept}) => decisions.add(
    EventDecision(
      id: 'dec-${_nextDecisionId++}',
      eventId: eventId,
      memberId: memberId,
      accept: accept,
      decidedBySystem: false,
      decidedAt: _clock(),
    ),
  );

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

  _RequestRules get _rules => _RequestRules(
    people: people?.call() ?? const [],
    policies: policies,
    decisions: decisions,
    testSide: testSide(),
    practises: practises(),
  );

  /// The signed-in member among the space's [people]; null when they are not
  /// an active one.
  DemoSpacePerson? get _reader => people
      ?.call()
      .where((p) => p.member.id == respondingMemberId && p.member.status == MemberStatus.active)
      .firstOrNull;

  /// The payment the signed-in person records on an invoice or an order of [customerId], not filed yet.
  WorkspaceEvent invoicePayment({
    required String id,
    required String customerId,
    required Map<String, Object?> payload,
  }) => WorkspaceEvent(
    id: id,
    workspaceId: workspaceId,
    type: EventType.payment,
    action: EventAction.created,
    actorMemberId: respondingMemberId,
    subjectMemberId: customerId,
    payload: payload,
    status: EventStatus.pending,
    createdAt: _clock(),
  );

  /// Files [event] as decided now; whoever calls books what it stands for.
  void recordConfirmed(WorkspaceEvent event) =>
      events.add(event.copyWith(status: EventStatus.confirmed, decidedAt: _clock()));

  /// Whether [payment], just recorded on an invoice, waits for a second person, as take_invoice_payment_v1 decides:
  /// by a rule for payments, or on one's own invoice unless the owner is alone or their rule lets them validate their
  /// own.
  bool invoicePaymentWaits(WorkspaceEvent payment) {
    final rules = _rules;
    if (payment.actorMemberId != payment.subjectMemberId) {
      return rules.hasRule(payment) && !rules.settlesWhenRecorded(payment);
    }
    final rule = policyFor(payment.type.dbName, policies);
    final validatesOwn = (decider?.call()?.isOwner ?? false) &&
        rules.hasRule(payment) &&
        rule.ownerMaySelfValidate &&
        rule.requiredCount <= 1 &&
        !rule.sequential;
    return !rules.alone(payment, payment.actorMemberId) && !validatesOwn;
  }

  /// Files [event], a charge or payment just recorded; for a person without an account it stands at once where it may.
  Future<void> record(WorkspaceEvent event) async {
    events.add(event);
    await settleRecorded(event.id);
  }

  /// As settle_recorded_event: confirms the charge or payment [eventId] just recorded for a person without an account,
  /// unless the business has a rule for it that does not let whoever recorded it decide alone. Their yes is on record.
  Future<void> settleRecorded(String eventId) async {
    final event = events[_at(eventId)];
    if (!event.isPending || !_rules.settlesWhenRecorded(event)) return;
    _addDecision(eventId, event.actorMemberId, accept: true);
    await _confirm(event);
    if (_rules.hasRule(event)) _recordAlone(event, accept: true);
  }

  /// [event] decided now with [status]; it keeps that the person it is about was not asked because they had left.
  WorkspaceEvent _decidedAs(WorkspaceEvent event, EventStatus status) => event.copyWith(
    status: status,
    decidedAt: _clock(),
    payload: _rules.notAskedAsLeft(event) ? {...event.payload, 'subject_left': true} : event.payload,
  );

  /// Confirms [event] and lets the other stores follow.
  Future<void> _confirm(WorkspaceEvent event) async {
    final i = _at(event.id);
    events[i] = _decidedAs(event, EventStatus.confirmed);
    await onDecided?.call(events[i], accepted: true);
  }

  /// The waiting requests of [memberId] nobody else is going to answer, which the signed-in member may decide.
  List<WorkspaceEvent> _stuckOf(String memberId) {
    final me = _reader;
    if (me == null) return const [];
    return [
      for (final e in events)
        if (e.isPending && e.subjectMemberId == memberId && _rules.isStuck(e) && _rules.mayDecide(e, me.member.id)) e,
    ];
  }

  /// What stuck_decisions_v1 answers for [waiting], the requests of [memberId].
  static StuckDecision _stuck(String memberId, List<WorkspaceEvent> waiting) {
    final charges = waiting.where((e) => e.type == EventType.serviceCharge);
    final payments = waiting.where((e) => e.type == EventType.payment);
    int sum(Iterable<WorkspaceEvent> of) => of.fold(0, (total, e) => total + (e.payloadAmountMinor ?? 0));
    return StuckDecision(
      memberId: memberId,
      charges: charges.length,
      chargesMinor: sum(charges),
      payments: payments.length,
      paymentsMinor: sum(payments),
      revision: [for (final e in waiting) '${e.id}:${e.payloadAmountMinor}'].join(','),
    );
  }

  @override
  Future<List<StuckDecision>> fetchStuckDecisions(String workspaceId) async => [
    for (final id in {for (final e in events) e.subjectMemberId})
      if (_stuckOf(id) case final waiting when waiting.isNotEmpty) _stuck(id, waiting),
  ];

  /// The settlements done, by their request id.
  final _settled = <String, StuckSettlement>{};

  @override
  Future<StuckSettlement> settleStuckDecision(
    String workspaceId,
    StuckDecision seen, {
    required bool book,
    required String requestId,
  }) async {
    if (_settled[requestId] case final done?) return done;
    final waiting = _stuckOf(seen.memberId);
    if (waiting.isEmpty || _stuck(seen.memberId, waiting).revision != seen.revision) {
      throw _refused(DkCode.dk409, 'what waits for this person changed since it was read');
    }
    for (final event in waiting) {
      final decided = decisions.any((d) => d.eventId == event.id && d.memberId == respondingMemberId);
      if (!decided) {
        await respond(event.id, accept: book);
      } else if (book && _rules.hasItsYeses(event)) {
        await _confirm(event);
      }
    }
    final stayed = [
      for (final e in events)
        if (e.isPending &&
            e.subjectMemberId == seen.memberId &&
            (e.type == EventType.payment || e.type == EventType.serviceCharge) &&
            _mayRead(e))
          e,
    ];
    return _settled[requestId] = StuckSettlement(
      settled: waiting.where((e) => !events[_at(e.id)].isPending).length,
      stayed: stayed.length,
      waitsFor: <String>{
        if (_reader case final me?)
          for (final e in stayed) ..._rules.waits(e, me).waits.who,
      }.toList(),
    );
  }

  /// The request each withdrawal was asked for, by its request id.
  final _withdrawals = <String, String>{};

  /// Where the request [eventId] is among [events], or -1.
  int _at(String eventId) => events.indexWhere((e) => e.id == eventId);

  /// As withdraw_event_v1: by whoever asked, for the kinds taken back here,
  /// while nobody decided it; a repeated request answers its first answer.
  @override
  Future<void> withdraw(
    String workspaceId,
    String eventId, {
    required String requestId,
  }) async {
    final i = _at(eventId);
    if (i < 0 || events[i].workspaceId != workspaceId || events[i].actorMemberId != respondingMemberId) {
      throw _refused(DkCode.dkn01, 'a request is withdrawn by whoever asked', {'reason': 'event'});
    }
    final event = events[i];
    if (!_withdrawable(event)) {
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

  /// As cancel_reservation: the request that waits for the booking [reservationId] is taken back with it.
  void endBookingRequest(String reservationId) {
    for (var i = 0; i < events.length; i++) {
      final e = events[i];
      if (e.reservationId != reservationId || !e.isPending) continue;
      if (e.type != EventType.reservation && e.type != EventType.spaceReservation) continue;
      events[i] = e.copyWith(
        status: EventStatus.withdrawn,
        decidedAt: _clock(),
        payload: {...e.payload, 'withdrawn_by': respondingMemberId},
      );
    }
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

  /// Whether a payout of the credit note [invoiceId] waits for its decision.
  bool refundWaits(String invoiceId) => events.any(
    (e) =>
        e.type == EventType.refund &&
        e.status == EventStatus.pending &&
        e.payload['invoice_id'] == invoiceId,
  );

  /// Files the request to pay a credit note back with its [payload]; answers its id.
  String requestRefund({
    required String workspaceId,
    required String subjectMemberId,
    required DateTime at,
    required Map<String, Object?> payload,
  }) => _file(EventType.refund, 'refund', workspaceId, subjectMemberId, at, payload);

  /// Files the request that decides a part of a credit note that was recorded and waits, with its [payload]; answers
  /// its id.
  String requestRefundPart({
    required String workspaceId,
    required String subjectMemberId,
    required DateTime at,
    required Map<String, Object?> payload,
  }) => _file(EventType.invoicePayment, 'invpay', workspaceId, subjectMemberId, at, payload);

  /// Files a waiting request of [type] by the person who acts; its id starts with [prefix].
  String _file(
    EventType type,
    String prefix,
    String workspaceId,
    String subjectMemberId,
    DateTime at,
    Map<String, Object?> payload,
  ) {
    final id = '$prefix-${events.length + 1}';
    events.add(
      WorkspaceEvent(
        id: id,
        workspaceId: workspaceId,
        type: type,
        action: EventAction.created,
        actorMemberId: respondingMemberId,
        subjectMemberId: subjectMemberId,
        payload: payload,
        status: EventStatus.pending,
        createdAt: at,
      ),
    );
    return id;
  }

  @override
  Future<String> requestInvoiceWriteoff(
    String invoiceId, {
    String reason = '',
  }) async {
    // the rest is given up only once every payment of the invoice is decided, as the server refuses it
    final waiting = events
        .where((e) => e.type == EventType.invoicePayment && e.isPending && e.payload['invoice_id'] == invoiceId)
        .fold<int>(0, (sum, e) => sum + (e.payload['paid_cents'] as int? ?? 0));
    if (waiting > 0) {
      throw PostgrestException(
        message: 'a payment of this invoice waits for approval',
        code: DkCode.dki17,
        details: '{"waiting_cents": $waiting}',
      );
    }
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
    // going back to the usual terms goes on
    if (!terms.isEmpty) requireFunction?.call(WorkspaceFeature.memberPaymentTerms);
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
    requireFunction?.call(WorkspaceFeature.deletionRequests);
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
  Future<int> fetchWaitingHalfDays(
    String workspaceId, {
    required String memberId,
    required String period,
  }) async => [
    for (final e in events)
      if (e.workspaceId == workspaceId &&
          _mayRead(e) &&
          e.type == EventType.quota &&
          e.isPending &&
          e.actorMemberId == memberId &&
          e.payload['period'] == period)
        if (e.payload['half_days'] case final int halfDays) halfDays,
  ].fold<int>(0, (sum, halfDays) => sum + halfDays);

  @override
  Future<String> requestQuotaExtension(
    String workspaceId, {
    required String requestId,
    required String period,
    required int halfDays,
  }) async {
    final content = (respondingMemberId, period, halfDays);
    if (_quotaRequests.answerTo(requestId, content) case final known?) return known;
    // Mirrors request_quota_extension: a pending self-initiated 'quota'
    // event that validators decide, one per request id.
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
    return _quotaRequests.keep(requestId, content, event.id);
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

// Who can answer a waiting request, for whom it waits, and which requests are taken back: the rules request_deciders,
// request_decided_alone, request_waits_json and request_withdrawable hold on a server.

/// One person of a space: their membership, the name the directory shows and the rights they hold now.
typedef DemoSpacePerson = ({Member member, String name, Set<WorkspacePermission> rights});

/// Whether [me], who holds [held], reads [e] under its [rule]. With [ownCounts] off, having asked for it or being the
/// person it is about does not count.
bool _readsEvent(
  Member me,
  Set<WorkspacePermission> held,
  WorkspaceEvent e,
  ValidationPolicy rule, {
  bool ownCounts = true,
}) {
  if (me.status != MemberStatus.active) return false;
  // a privacy incident is read with managePrivacy held now, whoever recorded it or is asked to validate it
  if (e.type == EventType.privacyIncident && !held.contains(WorkspacePermission.managePrivacy)) return false;
  // an attempt not checked is read with viewFinances, whatever else would grant it
  if (e.type == EventType.paymentAttemptUnreadable && !held.contains(WorkspacePermission.viewFinances)) return false;
  if (ownCounts && (e.actorMemberId == me.id || e.subjectMemberId == me.id)) return true;
  if (eventTypeViewPermissions(e.type.dbName).any(held.contains)) return true;
  return rule.validatorScope == 'members' ||
      (rule.validatorScope == 'listed' && rule.eligibleAdminIds.contains(me.id));
}

/// The kinds of request taken back where they are listed; the others have a command of their own.
const _withdrawableTypes = {
  EventType.commitmentVariance,
  EventType.expenseRepartition,
  EventType.invoiceIssue,
  EventType.invoiceVoid,
  EventType.invoiceWriteoff,
  EventType.leaseChange,
  EventType.matrixChange,
  EventType.payment,
  EventType.paymentTermsChange,
  EventType.priceNegotiation,
  EventType.quota,
  EventType.refund,
  EventType.reservationDelete,
  EventType.roleChange,
  EventType.serviceCharge,
  EventType.sessionLateCheckIn,
  EventType.sessionSubstitute,
  EventType.memberAbsence,
  EventType.projectTime,
  EventType.usageCorrection,
  EventType.usageRecordDelete,
};

/// Whether [e] is taken back with `withdraw`. A planned pause or change of a share is cancelled where it was planned.
bool _withdrawable(WorkspaceEvent e) =>
    _withdrawableTypes.contains(e.type) ||
    ((e.type == EventType.memberStatusChange || e.type == EventType.subscriptionChange) &&
        !e.payload.containsKey('change_id'));

/// What one space knows when it says who decides: its [people], its [policies] and the [decisions] taken.
class _RequestRules {
  const _RequestRules({
    required this.people,
    required this.policies,
    required this.decisions,
    this.testSide = false,
    this.practises = false,
  });

  final List<DemoSpacePerson> people;
  final List<ValidationPolicy> policies;
  final List<EventDecision> decisions;

  /// The business is on its test side now.
  final bool testSide;

  /// The business only ever was a test side: its owner decides their own requests alone.
  final bool practises;

  ValidationPolicy _rule(WorkspaceEvent e) => policyFor(e.type.dbName, policies);

  Member? _member(String id) => people.where((p) => p.member.id == id).firstOrNull?.member;

  /// Whether the person [e] is about has the say on it: only with a login, and until they leave. Otherwise the rule decides
  /// alone.
  bool _subjectDecides(WorkspaceEvent e) =>
      e.subjectDecides && !(_member(e.subjectMemberId)?.isManaged ?? false) && !_hasLeft(e.subjectMemberId);

  /// Whether the member [id] has left.
  bool _hasLeft(String id) => _member(id)?.status == MemberStatus.exited;

  /// Whether [e] is decided without the yes of the person it is about because they left, as request_marks_subject_left.
  bool notAskedAsLeft(WorkspaceEvent e) =>
      e.subjectDecides &&
      _hasLeft(e.subjectMemberId) &&
      !(_member(e.subjectMemberId)?.isManaged ?? true) &&
      !decisions.any((d) => d.eventId == e.id && d.memberId == e.subjectMemberId);

  /// Whether the business has a rule for requests like [e].
  bool hasRule(WorkspaceEvent e) => policies.any((p) => p.eventType == e.type.dbName || p.eventType == null);

  /// Whether nobody but whoever recorded the charge or payment [e] has to decide it, as recorded_event_settles.
  bool settlesWhenRecorded(WorkspaceEvent e) =>
      (e.type == EventType.payment || e.type == EventType.serviceCharge) &&
      (_member(e.subjectMemberId)?.isManaged ?? false) &&
      (!hasRule(e) || alone(e, e.actorMemberId));

  /// Whether the waiting charge or payment [e] of a person without a login waits for nobody: whoever recorded it decides
  /// it, or it has every yes the rule asks for.
  bool isStuck(WorkspaceEvent e) {
    if (settlesWhenRecorded(e)) return true;
    if (e.type != EventType.payment && e.type != EventType.serviceCharge) return false;
    if (!(_member(e.subjectMemberId)?.isManaged ?? false)) return false;
    return hasItsYeses(e);
  }

  /// Whether the answers given to [e] are all its rule asks for, as request_has_its_yeses.
  bool hasItsYeses(WorkspaceEvent e) {
    final rule = _rule(e);
    final yes = {for (final d in decisions) if (d.eventId == e.id && d.accept) d.memberId};
    if (practises && alone(e, e.actorMemberId) && yes.contains(e.actorMemberId)) return true;
    return yes.length >= (rule.requiredCount < 1 ? 1 : rule.requiredCount) &&
        (!rule.ownerRequired || yes.any((id) => id != null && (_member(id)?.isOwner ?? false)));
  }

  /// Whether [memberId] may decide [e]: among its deciders, or the owner who asked and decides alone or by the rule.
  bool mayDecide(WorkspaceEvent e, String memberId) =>
      deciders(e).contains(memberId) ||
      alone(e, memberId) ||
      (e.actorMemberId == memberId &&
          _rule(e).ownerMaySelfValidate &&
          (_member(memberId)?.isOwner ?? false));

  /// Whether [e] waits for the person it is about although they are not active: they have the say and a login, and have
  /// not answered.
  bool _away(WorkspaceEvent e) {
    final subject = _member(e.subjectMemberId);
    return _subjectDecides(e) &&
        subject != null &&
        !subject.isManaged &&
        subject.status != MemberStatus.active &&
        !decisions.any((d) => d.eventId == e.id && d.memberId == subject.id);
  }

  /// Whether [rule] names [m], with or without a login. The owner always is.
  static bool _names(ValidationPolicy rule, Member m) =>
      m.isOwner ||
      switch (rule.validatorScope) {
        'members' => true,
        'listed' => rule.eligibleAdminIds.contains(m.id),
        'admins' =>
          m.isAdmin &&
              rule.adminsMayValidate &&
              (rule.eligibleAdminIds.isEmpty || rule.eligibleAdminIds.contains(m.id)),
        _ => false,
      };

  /// Whether [p], whom the rule names, has a login and may give a yes to [e] that counts.
  bool _mayAnswer(DemoSpacePerson p, WorkspaceEvent e, ValidationPolicy rule) {
    if (p.member.isManaged) return false;
    if (p.member.isOwner) return true;
    // a rule for one person that asks for the owner's yes is the owner's to decide: no other yes completes it
    if (rule.ownerRequired && rule.requiredCount <= 1) return false;
    return _readsEvent(p.member, p.rights, e, rule, ownCounts: e.type != EventType.memberJoin);
  }

  /// The people other than whoever asked who can answer [e] now.
  Set<String> deciders(WorkspaceEvent e) {
    final rule = _rule(e);
    final named = [
      for (final p in people)
        if (p.member.status == MemberStatus.active && p.member.id != e.actorMemberId && _names(rule, p.member)) p,
    ];
    final bySubject = _subjectDecides(e);
    final subject = _member(e.subjectMemberId);
    // the person it is about answers for the rule only when it names nobody else
    final subjectForRule = !bySubject && named.every((p) => p.member.id == e.subjectMemberId);
    return {
      for (final p in named)
        if (_mayAnswer(p, e, rule) && (p.member.id != e.subjectMemberId || subjectForRule)) p.member.id,
      if (bySubject && subject != null && !subject.isManaged && subject.status == MemberStatus.active) subject.id,
    };
  }

  /// Whether [e] cannot be completed with the people in [yes], who gave a yes or could: too few of them, or without the
  /// owner or the person it is about where theirs is asked for.
  bool _short(WorkspaceEvent e, ValidationPolicy rule, Set<String> yes) =>
      yes.length < rule.requiredCount ||
      (rule.ownerRequired && !yes.any((id) => _member(id)?.isOwner ?? false)) ||
      (_subjectDecides(e) && !yes.contains(e.subjectMemberId));

  /// Of the people [able] to answer [e], those [reader] is told it waits for.
  Set<String> _missing(WorkspaceEvent e, Set<String> able, String reader, {required bool isAlone}) {
    final rule = _rule(e);
    final decided = {for (final d in decisions) if (d.eventId == e.id) d.memberId};
    // of one yes, that of the person it is about when theirs is the one that counts
    final onlySubject = _subjectDecides(e) && rule.requiredCount <= 1 && !rule.ownerRequired && !isAlone;
    return {
      for (final id in able)
        if (!decided.contains(id) &&
            // never the reader's own request waiting for the reader
            (id != reader || reader != e.actorMemberId) &&
            (!onlySubject || id == e.subjectMemberId))
          id,
    };
  }

  /// Whether [memberId], the owner who asked for [e], decides it alone: as the only one who can under a rule for one
  /// person, where the say of a person with a login is never replaced, also while they cannot give it; or because the
  /// business only ever was a test side.
  bool alone(WorkspaceEvent e, String memberId) {
    final me = _member(memberId);
    return e.actorMemberId == memberId &&
        me != null &&
        me.isOwner &&
        me.status == MemberStatus.active &&
        (practises ||
            (_rule(e).requiredCount <= 1 &&
                deciders(e).isEmpty &&
                !(_subjectDecides(e) && !(_member(e.subjectMemberId)?.isManaged ?? true))));
  }

  /// What [me] reads of the waiting request [e].
  RequestWaits waits(WorkspaceEvent e, DemoSpacePerson me) {
    final rule = _rule(e);
    final asked = _member(e.actorMemberId);
    final isAlone = alone(e, e.actorMemberId);
    // the owner's own yes counts where the rule lets the owner decide their own, or where nobody else can
    final ownYes = rule.ownerMaySelfValidate && (asked?.isOwner ?? false) && asked!.status == MemberStatus.active;
    final away = _away(e);
    final able = {...deciders(e), if (away) e.subjectMemberId, if (isAlone || ownYes) e.actorMemberId};
    final yes = {
      ...able,
      for (final d in decisions)
        if (d.eventId == e.id && d.accept) ?d.memberId,
    };
    return RequestWaits(
      eventId: e.id,
      alone: isAlone,
      testSide: isAlone && testSide,
      short: !isAlone && _short(e, rule, yes),
      required: rule.requiredCount,
      able: yes.length,
      canWithdraw: e.actorMemberId == me.member.id && _withdrawable(e),
      away: away && _mayName(me),
      waits: _said(_missing(e, able, me.member.id, isAlone: isAlone), me),
    );
  }

  /// Who else than [me] decides the bills; null when [me] does not.
  ({List<String> who, int more})? bills(DemoSpacePerson me) {
    if (!me.rights.contains(WorkspacePermission.approveExpenses)) return null;
    return _said({
      for (final p in people)
        if (p.member.id != me.member.id &&
            !p.member.isManaged &&
            p.rights.contains(WorkspacePermission.approveExpenses))
          p.member.id,
    }, me);
  }

  /// Whether [me] may see the members, and so read their names.
  static bool _mayName(DemoSpacePerson me) =>
      me.rights.contains(WorkspacePermission.viewDirectory) || me.rights.contains(WorkspacePermission.manageMembers);

  /// The people [ids] as [me] may know them: at most five names and how many more, or a number only.
  ({List<String> who, int more}) _said(Set<String> ids, DemoSpacePerson me) {
    final names = [
      if (_mayName(me))
        for (final p in people)
          if (ids.contains(p.member.id) && p.name.isNotEmpty) p.name,
    ]..sort();
    final who = names.take(5).toList();
    return (who: who, more: ids.length - who.length);
  }
}
