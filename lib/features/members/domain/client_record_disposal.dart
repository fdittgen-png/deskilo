// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The disposal of client records the business no longer keeps: what is due on a day of the business's own clock, what a
// person has to look at first, and what became of each record that was chosen. None of it carries a purpose or a note.
// Pure Dart: what the server sent, read once; a word this app does not know is kept as unknown and never acted on.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'client_record.dart';

/// What a policy does to a record at its end.
enum DisposalAction {
  /// Nothing that says whose record it was stays.
  anonymise('anonymise'),

  /// The record and its notes go.
  erase('erase'),

  /// The record is kept whole and is no longer changed.
  archive('archive'),

  /// A word this app does not know: the record cannot be chosen.
  unknown('');

  const DisposalAction(this.wire);

  final String wire;

  /// The action [raw] names.
  static DisposalAction fromWire(String? raw) => switch (raw) {
    'anonymise' => anonymise,
    'erase' => erase,
    'archive' => archive,
    _ => unknown,
  };

  /// Whether what it does can never be taken back.
  bool get isFinal => this == anonymise || this == erase;
}

/// Why a record is due.
enum DisposalCause {
  /// It reached the end of its policy.
  policy,

  /// Its client erased their membership while a hold kept the record.
  membershipErasure,

  /// A word this app does not know: the record cannot be chosen.
  unknown;

  /// The cause [raw] names.
  static DisposalCause fromWire(String? raw) => switch (raw) {
    'policy' => policy,
    'membership_erasure' => membershipErasure,
    _ => unknown,
  };
}

/// Why a person has to look at a record before anything is done with it.
enum DisposalReviewReason {
  noPolicy,
  policyRetired,
  policyNotInForce,
  policyChanged,
  noPeriod,

  /// A word this app does not know.
  unknown;

  /// The reason [raw] names.
  static DisposalReviewReason fromWire(String? raw) => switch (raw) {
    'no_policy' => noPolicy,
    'policy_retired' => policyRetired,
    'policy_not_in_force' => policyNotInForce,
    'policy_changed' => policyChanged,
    'no_period' => noPeriod,
    _ => unknown,
  };
}

/// One record of the preview, as both of its parts show it.
class DisposalRecord {
  const DisposalRecord({
    required this.recordId,
    required this.memberId,
    required this.memberName,
    required this.category,
    required this.state,
    required this.createdAt,
    required this.revision,
    required this.noteRevisions,
    required this.policyName,
    required this.policyVersion,
    required this.held,
  });

  /// Reads what both parts of the preview have in common through [r].
  factory DisposalRecord.read(JsonReader r) => DisposalRecord(
    recordId: r.string('record_id'),
    memberId: r.string('member_id'),
    memberName: r.stringOr('member_name'),
    category: ClientRecordCategory.fromWire(r.stringOrNull('category')),
    state: ClientRecordState.fromWire(r.stringOrNull('state')),
    createdAt: r.dateTime('created_at'),
    revision: r.integer('revision'),
    noteRevisions: r.integer('note_revisions'),
    policyName: r.stringOr('policy_name'),
    policyVersion: r.intOrNull('policy_version'),
    // a hold that is not said is taken for one: only a clear no lets a record go
    held: r.raw('held') != false,
  );

  final String recordId;

  /// The client the record is about.
  final String memberId;

  /// The client's name; empty when nothing of it is left.
  final String memberName;
  final ClientRecordCategory category;
  final ClientRecordState state;
  final DateTime createdAt;

  /// The revision the preview saw: a record changed since is left out of the run.
  final int revision;

  /// How many note revisions the preview saw: a note written since leaves the record out as well.
  final int noteRevisions;

  /// The name of the policy the record is kept under; empty when it has none.
  final String policyName;

  /// The version of the policy the record names; null when it has none.
  final int? policyVersion;

  /// Whether a hold keeps the record.
  final bool held;
}

/// A record that is due: what will be done with it, why, and since when.
class DueRecord {
  const DueRecord({required this.record, required this.action, required this.cause, required this.dueOn});

  factory DueRecord.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_disposal_preview_v1.due');
    return DueRecord(
      record: DisposalRecord.read(r),
      action: DisposalAction.fromWire(r.stringOrNull('action')),
      cause: DisposalCause.fromWire(r.stringOrNull('cause')),
      dueOn: r.dateTime('due_on'),
    );
  }

  final DisposalRecord record;
  final DisposalAction action;
  final DisposalCause cause;

  /// The day it became due, in the business's own clock.
  final DateTime dueOn;

  /// Whether a person may choose it: no hold keeps it, and this app can say what would be done and why.
  bool get choosable => !record.held && action != DisposalAction.unknown && cause != DisposalCause.unknown;

  /// What was chosen: the record as it stood with what would be done to it. After the record or its action changed it is
  /// another choice, which nobody made.
  String get choice =>
      [record.recordId, record.revision, record.noteRevisions, record.policyVersion, action.wire, cause.name].join('|');
}

/// A record no policy disposes of, with the reason.
class ReviewRecord {
  const ReviewRecord({required this.record, required this.reason, this.policyVersionNow});

  factory ReviewRecord.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_disposal_preview_v1.to_review');
    return ReviewRecord(
      record: DisposalRecord.read(r),
      reason: DisposalReviewReason.fromWire(r.stringOrNull('reason')),
      policyVersionNow: r.intOrNull('policy_version_now'),
    );
  }

  final DisposalRecord record;
  final DisposalReviewReason reason;

  /// The version the policy has now; null when the record names none.
  final int? policyVersionNow;
}

/// What is due and what is to review on [day].
class DisposalPreview {
  const DisposalPreview({
    required this.today,
    required this.day,
    required this.due,
    required this.dueTotal,
    required this.toReview,
    required this.toReviewTotal,
  });

  factory DisposalPreview.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_disposal_preview_v1');
    return DisposalPreview(
      today: r.dateTime('today'),
      day: r.dateTime('day'),
      due: [for (final row in r.requiredList('due')) DueRecord.fromJson(row)],
      dueTotal: r.integer('due_total'),
      toReview: [for (final row in r.requiredList('to_review')) ReviewRecord.fromJson(row)],
      toReviewTotal: r.integer('to_review_total'),
    );
  }

  /// Today, in the business's own clock.
  final DateTime today;

  /// The day the preview is of: today or a later one.
  final DateTime day;

  /// The records due, at most what one run takes; those a hold keeps come last.
  final List<DueRecord> due;

  /// How many are due in all.
  final int dueTotal;
  final List<ReviewRecord> toReview;

  /// How many are to review in all.
  final int toReviewTotal;

  /// Whether it only looks ahead: a run judges on today, so nothing of a later day can be disposed of.
  bool get looksAhead => day.isAfter(today);
}

/// What became of one record that was chosen.
sealed class DisposalResult {
  const DisposalResult();
}

/// It was done, by [action].
final class DisposalDone extends DisposalResult {
  const DisposalDone(this.action);

  final DisposalAction action;
}

/// It was left as it is, for [reason].
final class DisposalLeftOut extends DisposalResult {
  const DisposalLeftOut(this.reason);

  final DisposalLeftOutReason reason;
}

/// The part that was to dispose of it failed, and nothing of the record was changed.
final class DisposalFailed extends DisposalResult {
  const DisposalFailed();
}

/// The answer says nothing this app can read about it.
final class DisposalUntold extends DisposalResult {
  const DisposalUntold();
}

/// Why a chosen record was left as it is.
enum DisposalLeftOutReason {
  changed,
  held,
  notDue,
  toReview,
  gone,

  /// A word this app does not know.
  unknown;

  /// The reason [raw] names.
  static DisposalLeftOutReason fromWire(String? raw) => switch (raw) {
    'changed' => changed,
    'held' => held,
    'not_due' => notDue,
    'to_review' => toReview,
    'gone' => gone,
    _ => unknown,
  };
}

/// The answer of a run: what became of each record, by its id.
class DisposalAnswer {
  const DisposalAnswer(this.results);

  factory DisposalAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_disposal_run_v1');
    return DisposalAnswer({
      for (final (id, row) in _rows(r, 'done')) id: DisposalDone(_done(row.stringOrNull('outcome'))),
      for (final (id, row) in _rows(r, 'left_out'))
        id: DisposalLeftOut(DisposalLeftOutReason.fromWire(row.stringOrNull('reason'))),
      for (final (id, _) in _rows(r, 'failed')) id: const DisposalFailed(),
    });
  }

  /// The rows of the part [key] with the record each is about.
  static Iterable<(String, JsonReader)> _rows(JsonReader r, String key) sync* {
    for (final row in r.requiredList(key)) {
      final read = JsonReader.of(row, context: 'client_record_disposal_run_v1.$key');
      yield (read.string('record_id'), read);
    }
  }

  /// The action the outcome [raw] says was done.
  static DisposalAction _done(String? raw) => switch (raw) {
    'anonymised' => DisposalAction.anonymise,
    'erased' => DisposalAction.erase,
    'archived' => DisposalAction.archive,
    _ => DisposalAction.unknown,
  };

  final Map<String, DisposalResult> results;

  /// What became of [recordId]: a record the answer does not name is untold, never taken for done.
  DisposalResult of(String recordId) => results[recordId] ?? const DisposalUntold();
}

/// The door to the disposal: the preview, which is no read of a record, and the run.
abstract interface class ClientRecordDisposalRepository {
  /// What is due and what is to review on [day], or today without one.
  Future<DisposalPreview> preview(String workspaceId, {DateTime? day});

  /// Disposes of [records] as the preview gave them; the same [requestId] with the same records in the same order is
  /// answered as it was the first time.
  Future<DisposalAnswer> run(String workspaceId, List<DueRecord> records, {required String requestId});
}
