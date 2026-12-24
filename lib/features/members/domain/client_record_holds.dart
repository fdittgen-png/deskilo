// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What keeps a client record: the holds in place, on one record or on the whole business, and the policies a record can be
// put under. A hold says who placed it, when and why, and of its record no more than the preview of a disposal does.
// Pure Dart: what the server sent, read once; a word this app does not know is kept as unknown.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/failure/app_failure.dart';
import 'client_record.dart';
import 'client_record_disposal.dart';

/// What a hold keeps.
enum HoldScope {
  /// Every client record of the business.
  business,

  /// One record.
  record,

  /// A word this app does not know.
  unknown;

  /// The scope [raw] names.
  static HoldScope fromWire(String? raw) => switch (raw) {
    'business' => business,
    'record' => record,
    _ => unknown,
  };
}

/// The record a hold keeps, as far as the list of holds shows it.
class HeldRecord {
  const HeldRecord({
    required this.recordId,
    required this.memberId,
    required this.memberName,
    required this.category,
    required this.createdAt,
    required this.state,
  });

  /// The record in the server's [json].
  factory HeldRecord.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_holds_v1.record');
    return HeldRecord(
      recordId: r.string('record_id'),
      memberId: r.string('member_id'),
      memberName: r.stringOr('member_name'),
      category: ClientRecordCategory.fromWire(r.stringOrNull('category')),
      createdAt: r.dateTime('created_at'),
      state: ClientRecordState.fromWire(r.stringOrNull('state')),
    );
  }

  /// What the disposal page shows of [record], for the sheet that places a hold on it.
  factory HeldRecord.of(DisposalRecord record) => HeldRecord(
    recordId: record.recordId,
    memberId: record.memberId,
    memberName: record.memberName,
    category: record.category,
    createdAt: record.createdAt,
    state: record.state,
  );

  final String recordId;

  /// The client the record is about.
  final String memberId;

  /// The client's name; empty when nothing of it is left.
  final String memberName;
  final ClientRecordCategory category;
  final DateTime createdAt;
  final ClientRecordState state;
}

/// One hold in place.
class ClientRecordHold {
  const ClientRecordHold({
    required this.id,
    required this.scope,
    required this.placedByName,
    required this.placedAt,
    required this.reason,
    this.record,
  });

  /// The hold in a row of the server's answer.
  factory ClientRecordHold.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_holds_v1.items');
    final scope = HoldScope.fromWire(r.stringOrNull('scope'));
    return ClientRecordHold(
      id: r.string('id'),
      scope: scope,
      placedByName: r.stringOr('placed_by_name'),
      placedAt: r.dateTime('placed_at'),
      reason: r.string('reason'),
      record: scope == HoldScope.record ? HeldRecord.fromJson(r.raw('record')) : null,
    );
  }

  final String id;
  final HoldScope scope;

  /// Who placed it; empty once their account carries no name.
  final String placedByName;
  final DateTime placedAt;
  final String reason;

  /// The record it keeps; null for a hold on the whole business.
  final HeldRecord? record;

  /// Whether it keeps the record [recordId].
  bool keeps(String recordId) => scope == HoldScope.business || record?.recordId == recordId;
}

/// One page of the holds in place: the one on the whole business first, then those on records from the oldest on.
class ClientRecordHoldsPage {
  const ClientRecordHoldsPage({required this.items, required this.next});

  /// The page in the server's answer.
  factory ClientRecordHoldsPage.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_holds_v1');
    return ClientRecordHoldsPage(
      items: [for (final i in r.requiredList('items')) ClientRecordHold.fromJson(i)],
      next: r.raw('next'),
    );
  }

  final List<ClientRecordHold> items;

  /// The key of the next page, passed on as the server gave it; null when this page is the last.
  final Object? next;
}

/// A policy a record can be put under now.
class NamablePolicy {
  const NamablePolicy({
    required this.id,
    required this.name,
    required this.category,
    required this.periodMonths,
    required this.action,
  });

  /// The policy in a row of the server's answer.
  factory NamablePolicy.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_policies_v1.items');
    return NamablePolicy(
      id: r.string('id'),
      name: r.string('name'),
      category: ClientRecordCategory.fromWire(r.stringOrNull('category')),
      periodMonths: r.integer('period_months'),
      action: DisposalAction.fromWire(r.stringOrNull('action')),
    );
  }

  final String id;
  final String name;

  /// The kind of record it keeps.
  final ClientRecordCategory category;

  /// How many months it keeps a record.
  final int periodMonths;

  /// What happens to a record at the end.
  final DisposalAction action;

  /// Whether a record of [kind] can be put under it by this app, which must be able to say what it does at the end.
  bool fits(ClientRecordCategory kind) =>
      kind != ClientRecordCategory.unknown && category == kind && action != DisposalAction.unknown;
}

/// Why the server refused to place or release a hold, or to put a record under a policy.
enum HoldRefusal {
  /// The person may not do it (any more), or the client records are off.
  closed,

  /// The reason is missing or too long.
  reason,

  /// The record is gone, or nothing in it says any more whose it was.
  recordGone,

  /// The same hold is already in place.
  inPlace,

  /// The hold is no longer in place: somebody released it.
  released,

  /// The record was changed since the page read it.
  changed,

  /// The record goes by the erasure of its client's membership, and by no policy.
  erasing,

  /// The policy no longer keeps records of this kind.
  policy,

  /// A refusal this app does not word.
  other;

  /// The refusal that [code] with its [details] stands for.
  static HoldRefusal of(String? code, String? details) => switch ((code, details)) {
    (DkCode.dkn01, _) => closed,
    (DkCode.dkx07, 'hold_reason') => reason,
    (DkCode.dkx07, 'hold_record') => recordGone,
    (DkCode.dkx07, 'hold_in_place') => inPlace,
    (DkCode.dkx07, 'hold_unknown') => released,
    (DkCode.dko05, _) => changed,
    (DkCode.dko01, 'record_archived') => erasing,
    (DkCode.dkx06, _) => policy,
    _ => other,
  };
}

/// The server is older than the lists of holds and policies: neither can be shown until it is updated.
class HoldsNotOnServer implements TypedRefusal {
  const HoldsNotOnServer();

  @override
  String toString() => 'the server has no list of holds on client records';
}

/// The door to what keeps the client records, for whoever administers them.
abstract interface class ClientRecordHoldsRepository {
  /// One page of the holds in place; [after] is the key the page before gave, null for the first. Throws
  /// [HoldsNotOnServer] on an older server.
  Future<ClientRecordHoldsPage> holds(String workspaceId, {Object? after});

  /// The policies a record can be put under now. Throws [HoldsNotOnServer] on an older server.
  Future<List<NamablePolicy>> policies(String workspaceId);

  /// Places a hold with its [reason] on the record [recordId], or on the whole business without one.
  Future<void> place(String workspaceId, {required String? recordId, required String reason, required String requestId});

  /// Releases the hold [holdId] with the [reason].
  Future<void> release(String workspaceId, String holdId, {required String reason, required String requestId});

  /// Puts the record [recordId], read at [revision], under the policy [policyId], and changes nothing else of it.
  Future<void> namePolicy(
    String workspaceId,
    String recordId, {
    required int revision,
    required String policyId,
    required String requestId,
  });
}
