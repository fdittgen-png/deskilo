// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The disposal of client records kept in memory, under the rules of the server: what is due is judged by the business's
// own day, a run judges every record again and names what it leaves out, each record goes in a part of its own, and a
// request id has one answer. The records themselves are somebody else's: they are asked through [DisposableRecords].
import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../../../core/time/business_day.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/client_record.dart';
import '../domain/client_record_disposal.dart';

/// The terms a policy has now.
class DisposalPolicy {
  const DisposalPolicy({
    this.id = '',
    this.category = ClientRecordCategory.operational,
    required this.name,
    required this.version,
    required this.effectiveFrom,
    this.periodMonths,
    this.fromLastContact = false,
    this.action = DisposalAction.anonymise,
    this.retired = false,
  });

  final String id;

  /// The kind of record it keeps.
  final ClientRecordCategory category;
  final String name;
  final int version;

  /// The day it comes into force.
  final DateTime effectiveFrom;

  /// How long it keeps a record; null when it names no period.
  final int? periodMonths;

  /// Whether it counts from the last contact with the client; from the record's own date otherwise.
  final bool fromLastContact;
  final DisposalAction action;
  final bool retired;
}

/// A record as its keeper has it, with all that decides whether it is due.
class DisposableRecord {
  const DisposableRecord({
    required this.recordId,
    required this.memberId,
    required this.memberName,
    required this.category,
    required this.state,
    required this.createdAt,
    required this.revision,
    required this.noteRevisions,
    this.policy,
    this.policyVersion,
    this.held = false,
    this.lastContactAt,
    this.sessionToCome = false,
    this.eraseAskedAt,
  });

  final String recordId;
  final String memberId;
  final String memberName;
  final ClientRecordCategory category;
  final ClientRecordState state;
  final DateTime createdAt;
  final int revision;
  final int noteRevisions;

  /// The policy it names, with the terms of now; null for none.
  final DisposalPolicy? policy;

  /// The version of the policy the record was put under.
  final int? policyVersion;
  final bool held;

  /// The latest of the last note and the end of the client's last session kept; null when there was neither.
  final DateTime? lastContactAt;

  /// Whether a session of the client is still to come: the last contact has not been then.
  final bool sessionToCome;

  /// Since when the client's membership is erased while a hold keeps the record.
  final DateTime? eraseAskedAt;
}

/// What the disposal asks of whoever keeps the records.
abstract interface class DisposableRecords {
  /// Every record of the business, but those made anonymous.
  Iterable<DisposableRecord> recordsOf(String workspaceId);

  /// Does [action] to a record; what it throws fails this record alone.
  void dispose(String workspaceId, String recordId, DisposalAction action);
}

/// How a record stands on a day: due with its action, cause and day, to review with a reason, or neither.
typedef _Verdict = ({DueRecord? due, ReviewRecord? review});

/// The disposal over records kept in memory.
class InMemoryClientRecordDisposal implements ClientRecordDisposalRepository {
  /// [now] and [timezoneOf] make the business's day; [mayAdminister] says whether the page is open to the person.
  InMemoryClientRecordDisposal({
    required this._records,
    required this._now,
    required this._timezoneOf,
    bool Function(String workspaceId)? mayAdminister,
    this._holds,
  }) : _mayAdminister = mayAdminister ?? ((_) => true);

  final DisposableRecords _records;
  final DateTime Function() _now;
  final String? Function(String workspaceId) _timezoneOf;
  final bool Function(String workspaceId) _mayAdminister;

  /// Whether a hold keeps a record, asked of whoever keeps the holds; without them only the record's own word counts.
  final bool Function(String workspaceId, String recordId)? _holds;

  /// Whether a hold keeps [r] now.
  bool _held(String workspaceId, DisposableRecord r) => r.held || (_holds?.call(workspaceId, r.recordId) ?? false);

  /// request id -> what it asked, what it answered.
  final Map<String, (String, DisposalAnswer)> _requests = {};

  /// How many records one answer and one run take: the size the server gives them.
  static const _most = 200;

  /// The refusal [code] with its [detail], as the server raises it.
  static PostgrestException _refused(String code, [String? detail]) =>
      PostgrestException(message: 'client record disposal: $code', code: code, details: detail);

  /// Refuses whoever may not administer the records, at every call.
  void _door(String workspaceId) {
    if (!_mayAdminister(workspaceId)) throw _refused(DkCode.dkn01);
  }

  /// The business's day at [instant].
  DateTime _dayOf(String workspaceId, DateTime instant) => businessDateOf(instant, _timezoneOf(workspaceId));

  /// [day] and [months] more, on the last day of a month that is shorter, as the server counts.
  static DateTime _monthsAfter(DateTime day, int months) {
    final lastDay = DateTime(day.year, day.month + months + 1, 0).day;
    return DateTime(day.year, day.month + months, math.min(day.day, lastDay));
  }

  /// How [r] stands on [day].
  _Verdict _judge(String workspaceId, DisposableRecord r, DateTime day) {
    final policy = r.policy;
    final record = DisposalRecord(
      recordId: r.recordId,
      memberId: r.memberId,
      memberName: r.memberName,
      category: r.category,
      state: r.state,
      createdAt: r.createdAt,
      revision: r.revision,
      noteRevisions: r.noteRevisions,
      policyName: policy?.name ?? '',
      policyVersion: r.policyVersion,
      held: _held(workspaceId, r),
    );
    _Verdict due(DisposalAction action, DisposalCause cause, DateTime on) =>
        (due: DueRecord(record: record, action: action, cause: cause, dueOn: on), review: null);
    _Verdict review(DisposalReviewReason reason) =>
        (due: null, review: ReviewRecord(record: record, reason: reason, policyVersionNow: policy?.version));
    const notDue = (due: null, review: null);

    // the erasure of the membership goes before any policy
    if (r.eraseAskedAt case final asked?) {
      return due(DisposalAction.erase, DisposalCause.membershipErasure, _dayOf(workspaceId, asked));
    }
    if (policy == null) return review(DisposalReviewReason.noPolicy);
    if (policy.retired) return review(DisposalReviewReason.policyRetired);
    if (policy.effectiveFrom.isAfter(day)) return review(DisposalReviewReason.policyNotInForce);
    if (policy.version != r.policyVersion) return review(DisposalReviewReason.policyChanged);
    if (r.state == ClientRecordState.archived && policy.action == DisposalAction.archive) return notDue;
    final months = policy.periodMonths;
    if (months == null) return review(DisposalReviewReason.noPeriod);
    if (policy.fromLastContact && r.sessionToCome) return notDue;
    final contact = r.lastContactAt;
    final start = policy.fromLastContact && contact != null && contact.isAfter(r.createdAt) ? contact : r.createdAt;
    final on = _monthsAfter(_dayOf(workspaceId, start), months);
    return on.isAfter(day) ? notDue : due(policy.action, DisposalCause.policy, on);
  }

  /// Which of two records stands first: the older, then the one with the lower id.
  static int _older(DisposalRecord a, DisposalRecord b) => switch (a.createdAt.compareTo(b.createdAt)) {
    0 => a.recordId.compareTo(b.recordId),
    final order => order,
  };

  /// Which of two due records stands first: those a hold keeps come last, so that they hide nothing that can go.
  static int _dueFirst(DueRecord a, DueRecord b) {
    if (a.record.held != b.record.held) return a.record.held ? 1 : -1;
    final byDay = a.dueOn.compareTo(b.dueOn);
    return byDay != 0 ? byDay : _older(a.record, b.record);
  }

  @override
  Future<DisposalPreview> preview(String workspaceId, {DateTime? day}) async {
    _door(workspaceId);
    final today = _dayOf(workspaceId, _now());
    final asked = day ?? today;
    if (asked.isBefore(today)) throw _refused(DkCode.dko01, 'day');
    final judged = [for (final r in _records.recordsOf(workspaceId)) _judge(workspaceId, r, asked)];
    final due = [for (final j in judged) ?j.due]..sort(_dueFirst);
    final review = [for (final j in judged) ?j.review]..sort((a, b) => _older(a.record, b.record));
    return DisposalPreview(
      today: today,
      day: asked,
      due: due.take(_most).toList(),
      dueTotal: due.length,
      toReview: review.take(_most).toList(),
      toReviewTotal: review.length,
    );
  }

  @override
  Future<DisposalAnswer> run(String workspaceId, List<DueRecord> records, {required String requestId}) async {
    // asked at every call: a right taken away refuses an answered request too
    _door(workspaceId);
    final asked = [
      workspaceId,
      for (final DueRecord(record: r) in records) [r.recordId, r.revision, r.noteRevisions, r.policyVersion].join('|'),
    ].join('\n');
    if (_requests[requestId] case (final before, final answer)?) {
      if (before != asked) throw _refused(DkCode.dkg07);
      return answer;
    }
    final ids = {for (final r in records) r.record.recordId};
    if (ids.isEmpty || ids.length > _most || ids.length != records.length) throw _refused(DkCode.dko01, 'records');
    final today = _dayOf(workspaceId, _now());
    final answer = DisposalAnswer({
      for (final chosen in records) chosen.record.recordId: _disposeOf(workspaceId, chosen.record, today),
    });
    _requests[requestId] = (asked, answer);
    return answer;
  }

  /// Judges the record [seen] in the preview again on [today], and disposes of it when it may go.
  DisposalResult _disposeOf(String workspaceId, DisposalRecord seen, DateTime today) {
    final now = _records.recordsOf(workspaceId).where((r) => r.recordId == seen.recordId).firstOrNull;
    if (now == null) return const DisposalLeftOut(DisposalLeftOutReason.gone);
    if (now.revision != seen.revision ||
        now.noteRevisions != seen.noteRevisions ||
        now.policyVersion != seen.policyVersion) {
      return const DisposalLeftOut(DisposalLeftOutReason.changed);
    }
    if (_held(workspaceId, now)) return const DisposalLeftOut(DisposalLeftOutReason.held);
    final verdict = _judge(workspaceId, now, today);
    final due = verdict.due;
    if (due == null) {
      return DisposalLeftOut(
        verdict.review == null ? DisposalLeftOutReason.notDue : DisposalLeftOutReason.toReview,
      );
    }
    try {
      _records.dispose(workspaceId, seen.recordId, due.action);
      return DisposalDone(due.action);
    } on Object catch (e, st) {
      // the answer names the record as failed, as the server's does, and the others go on
      TraceLogger.instance.error('members', 'a client record was not disposed of', error: e, stackTrace: st);
      return const DisposalFailed();
    }
  }
}
