// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1915 (0327) — a rights request as the server records it: when it was
// received, by when the space answers (one calendar month, or the
// extended date with its reason), and what happened, store by store.
// And, before erasing, what goes and what stays.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import '../../../core/vat/retention_assessment.dart';

/// #3278 (0666) — the incidents a privacy admin can record.
const privacyIncidentKinds = ['data_breach', 'wrong_invoice', 'other'];

/// The kinds of request the server accepts.
const rightsRequestKinds = [
  'access',
  'portability',
  'rectification',
  'restriction',
  'objection',
  'erasure',
];

/// The calendar day of a `date` column, as a local midnight.
DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

class RightsRequest implements SystemStamped {
  const RightsRequest({
    this.system = SystemColumns.none,
    required this.id,
    this.workspaceId,
    this.memberId,
    required this.kind,
    required this.status,
    required this.receivedAt,
    required this.dueOn,
    this.details = '',
    this.extendedDueOn,
    this.extensionReason,
    this.refusalReason,
    this.outcome = const {},
  });

  /// #2387 — read through [JsonReader]: a missing or mistyped column
  /// names [context] (the RPC), the key and the expected type.
  factory RightsRequest.fromJson(
    Map<String, dynamic> json, {
    String context = 'rights_request',
  }) {
    final r = JsonReader(json, context: context);
    final extended = r.dateTimeOrNull('extended_due_on');
    return RightsRequest(
      system: SystemColumns.fromRow(json),
      id: r.string('id'),
      workspaceId: r.stringOrNull('workspace_id'),
      memberId: r.stringOrNull('member_id'),
      kind: r.string('kind'),
      status: r.stringOr('status', 'received'),
      receivedAt: r.dateTime('received_at').toLocal(),
      dueOn: _day(r.dateTime('due_on')),
      details: r.stringOr('details'),
      extendedDueOn: extended == null ? null : _day(extended),
      extensionReason: r.stringOrNull('extension_reason'),
      refusalReason: r.stringOrNull('refusal_reason'),
      outcome: r.objectOrEmpty('outcome'),
    );
  }

  /// #992 — the server's stamp on this row.
  @override
  final SystemColumns system;

  final String id;

  /// The space whose controller the request is addressed to; null on a
  /// row that does not name one.
  final String? workspaceId;

  /// #3278 — the member the request is about, when the row names one.
  final String? memberId;
  final String kind;

  /// `received`, `extended`, `completed` or `refused`.
  final String status;

  /// [status] as this app reads it; a word it does not know is
  /// [RightsRequestStatus.unknown], which allows no action.
  RightsRequestStatus get state =>
      RightsRequestStatus.values.asNameMap()[status] ?? RightsRequestStatus.unknown;
  final DateTime receivedAt;
  final DateTime dueOn;
  final String details;
  final DateTime? extendedDueOn;
  final String? extensionReason;
  final String? refusalReason;

  /// removed / corrected / restricted / retained / pending_external /
  /// failed → the stores, as the controller recorded them.
  final Map<String, dynamic> outcome;

  /// The date the answer is due now: the extended one when extended.
  DateTime get answerBy => extendedDueOn ?? dueOn;

  /// The stores the controller recorded under [category] of [outcome], in
  /// its order; an entry without a store name is skipped.
  List<ErasureStore> outcomeStores(ErasureOutcome category) => [
    for (final store in JsonReader(
      outcome,
      context: 'rights_request.outcome',
    ).objects(category.wire, ErasureStore._read))
      if (store.store.trim().isNotEmpty) store,
  ];
}

/// One store in an erasure preview.
class ErasureStore {
  const ErasureStore({
    required this.store,
    this.count,
    this.basis,
    this.period,
    this.note,
    this.retention,
    this.keptFor = const [],
  });

  factory ErasureStore._read(JsonReader r) => ErasureStore(
    store: r.stringOr('store'),
    count: r.intOrNull('count'),
    basis: r.stringOrNull('basis'),
    period: r.stringOrNull('period'),
    note: r.stringOrNull('note'),
    retention: RetentionAssessment.fromJson(r.raw('retention')),
    keptFor: r.objects('kept_for', ProfileNeed._read),
  );

  final String store;
  final int? count;
  final String? basis;
  final String? period;
  final String? note;

  /// #2571 — what retention says of the records this store keeps (invoices,
  /// the ledger): held, kept until a day, or for a person to review.
  final RetentionAssessment? retention;

  /// What a profile that stays is needed for; empty for every other store and on an older server.
  final List<ProfileNeed> keptFor;
}

/// One thing a person's profile is still needed for when they erase their data in one business: [why], and the name of the
/// [business] where they are a member of it. A business they are not in is never named.
class ProfileNeed {
  const ProfileNeed(this.why, {this.business});

  /// Reads one entry of `kept_for`.
  factory ProfileNeed._read(JsonReader r) =>
      ProfileNeed(ProfileNeedKind.fromWire(r.stringOr('why')), business: r.stringOrNull('business'));

  final ProfileNeedKind why;
  final String? business;
}

/// The kinds of [ProfileNeed], as the server names them; one this app does not know is [unknown].
enum ProfileNeedKind {
  member('member'),
  paused('paused'),
  request('request'),
  invoices('invoices'),
  unknown('');

  const ProfileNeedKind(this.wire);

  final String wire;

  /// The kind the server calls [wire].
  static ProfileNeedKind fromWire(String wire) =>
      values.firstWhere((kind) => kind.wire == wire, orElse: () => unknown);
}

/// `preview_my_erasure`: what erasing would remove, restrict, keep (with
/// basis and period) and what lies outside this installation.
class ErasurePreview {
  const ErasurePreview({
    this.removed = const [],
    this.restricted = const [],
    this.retained = const [],
    this.pendingExternal = const [],
  });

  factory ErasurePreview.fromJson(
    Map<String, dynamic> json, {
    String context = 'preview_my_erasure',
  }) {
    final r = JsonReader(json, context: context);
    return ErasurePreview(
      removed: r.objects('removed', ErasureStore._read),
      restricted: r.objects('restricted', ErasureStore._read),
      retained: r.objects('retained', ErasureStore._read),
      pendingExternal: r.objects('pending_external', ErasureStore._read),
    );
  }

  final List<ErasureStore> removed;
  final List<ErasureStore> restricted;
  final List<ErasureStore> retained;
  final List<ErasureStore> pendingExternal;

  /// This preview with the stores of [other] after its own.
  ErasurePreview and(ErasurePreview other) => ErasurePreview(
    removed: [...removed, ...other.removed],
    restricted: [...restricted, ...other.restricted],
    retained: [...retained, ...other.retained],
    pendingExternal: [...pendingExternal, ...other.pendingExternal],
  );
}

/// #4418 -- a store an erasure preview or a request outcome names, decoded
/// once for its words; a store this app does not know is [unknown] and reads
/// as the controller wrote it.
enum ErasureStoreKind {
  messagesSent('messages_sent'),
  customAnswers('custom_answers'),
  absences('absences'),
  profile('profile'),
  openReservations('open_reservations'),
  invoices('invoices'),
  ledgerEntries('ledger_entries'),
  pastReservations('past_reservations'),
  membershipRow('membership_row'),
  customAnswersUnderHold('custom_answers_under_hold'),

  /// The records a business keeps on a client: one fixed sentence without a count, the same whether or not there are any.
  clientRecords('client_records'),

  /// The account somebody is paid to, with every earlier one: it goes with the membership.
  employeeBankAccount('employee_bank_account'),

  /// Since when and on what terms somebody was employed: the business keeps them.
  employmentTerms('employment_terms'),
  otherInstallations('other_installations'),
  deviceCaches('device_caches'),
  operatorBackups('operator_backups'),

  /// A store this app does not name.
  unknown('');

  const ErasureStoreKind(this.wire);

  /// The store as the controller names it.
  final String wire;

  /// [raw] as this app reads it; a store it does not know is [unknown].
  static ErasureStoreKind fromWire(String? raw) {
    for (final s in values) {
      if (s != unknown && s.wire == raw) return s;
    }
    return unknown;
  }
}

/// #4418 -- what a controller recorded for one store of a request, as the
/// outcome's category names it; a category this app does not know is
/// [failed], the outcome that asks for a look.
enum ErasureOutcome {
  removed('removed'),
  corrected('corrected'),
  restricted('restricted'),

  /// Kept: the controller also says why and for how long.
  retained('retained'),
  pendingExternal('pending_external'),
  failed('failed');

  const ErasureOutcome(this.wire);

  /// The category as the outcome stores it.
  final String wire;

  /// [raw] as this app reads it; anything else is [failed].
  static ErasureOutcome fromWire(String? raw) {
    for (final o in values) {
      if (o.wire == raw) return o;
    }
    return failed;
  }
}

/// #4418 -- where a rights request stands; the name is the stored word.
enum RightsRequestStatus {
  received,
  extended,
  completed,
  refused,

  /// A word this app does not know; [status] keeps it.
  unknown;

  /// Still waiting for an answer.
  bool get isOpen => this == received || this == extended;
}

/// A business the person has left and where something about them is still kept.
class LeftBusiness {
  const LeftBusiness({required this.id, required this.name, this.test = false});

  /// One row of my_left_businesses_v1.
  factory LeftBusiness.fromJson(Object? row) {
    final r = JsonReader.of(row, context: 'my_left_businesses_v1');
    return LeftBusiness(id: r.string('workspace_id'), name: r.string('name'), test: r.textOrAbsent('environment') == 'dev');
  }

  final String id;
  final String name;

  /// Whether it is the test side of a business.
  final bool test;
}
