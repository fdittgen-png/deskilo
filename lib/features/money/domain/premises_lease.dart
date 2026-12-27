// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'lease_places.dart';
import 'lease_use.dart';

export 'lease_places.dart' show LeasePlace;
// the answers of the repository below, for whoever implements it
export 'lease_use.dart' show LeaseAfter, LeasePlaceUse, LeaseStanding, LeaseUse, LeaseWeekly;

/// #2569 — the premises lease the space holds as tenant (`premises_leases`,
/// 0474). The server owns every rule; these are the shapes it answers with
/// and the commands it takes.

/// The permission that records the lease, its terms and its termination.
const leaseManagePermission = 'manageLease';

enum LeaseStatus {
  draft('draft'),
  active('active'),
  noticeGiven('notice_given'),
  ended('ended');

  const LeaseStatus(this.wire);

  final String wire;

  static LeaseStatus of(String? s) =>
      values.firstWhere((v) => v.wire == s, orElse: () => draft);
}

enum LeaseTermKind {
  rent('rent'),
  serviceChargeAdvance('service_charge_advance'),
  other('other');

  const LeaseTermKind(this.wire);

  final String wire;

  static LeaseTermKind of(String? s) =>
      values.firstWhere((v) => v.wire == s, orElse: () => rent);
}

/// One amount from a date. History: never edited, superseded by the next.
class LeaseTerm {
  const LeaseTerm({
    required this.id,
    required this.kind,
    required this.amountCents,
    required this.effectiveFrom,
    this.label = '',
    this.everyMonths = 1,
    this.effectiveTo,
    this.occurrencesDone = 0,
    this.textFacts,
  });

  factory LeaseTerm.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'lease term');
    return LeaseTerm(
      id: r.string('id'),
      kind: LeaseTermKind.of(r.stringOrNull('kind')),
      label: r.stringOr('label'),
      amountCents: r.integer('amount_cents'),
      everyMonths: r.intOrNull('every_months') ?? 1,
      effectiveFrom: DateTime.parse(r.string('effective_from')),
      effectiveTo: DateTime.tryParse(r.stringOr('effective_to')),
      occurrencesDone: r.intOrNull('occurrences_done') ?? 0,
      textFacts: r.objectOrNull('text')?.json,
    );
  }

  final String id;
  final LeaseTermKind kind;
  final String label;
  final int amountCents;
  final int everyMonths;
  final DateTime effectiveFrom;

  /// Null while the term is the one in force.
  final DateTime? effectiveTo;
  final int occurrencesDone;

  /// #3813 — what [label] says, as facts frozen with the term (0744), or
  /// null; the app prints them in the reader's language, [label] otherwise.
  final Map<String, Object?>? textFacts;

  bool get inForce => effectiveTo == null;
}

/// #2569 C2a -- the year-end settlement of the service charges: what the
/// lessor billed against the advances paid. Final once recorded.
class LeaseSettlement {
  const LeaseSettlement({
    required this.id,
    required this.periodStart,
    required this.periodEnd,
    required this.advancesCents,
    required this.actualCents,
    required this.balanceCents,
    required this.dueOn,
  });

  factory LeaseSettlement.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'lease settlement');
    return LeaseSettlement(
      id: r.string('id'),
      periodStart: DateTime.parse(r.string('period_start')),
      periodEnd: DateTime.parse(r.string('period_end')),
      advancesCents: r.integer('advances_cents'),
      actualCents: r.integer('actual_cents'),
      balanceCents: r.integer('balance_cents'),
      dueOn: DateTime.parse(r.string('due_on')),
    );
  }

  final String id;
  final DateTime periodStart;
  final DateTime periodEnd;
  final int advancesCents;
  final int actualCents;

  /// Billed minus advanced: positive is owed to the lessor, negative a credit.
  final int balanceCents;
  final DateTime dueOn;

  int get owedCents => balanceCents > 0 ? balanceCents : 0;
  int get creditCents => balanceCents < 0 ? -balanceCents : 0;
}

class PremisesLease {
  const PremisesLease({
    required this.id,
    required this.revision,
    required this.supplierId,
    required this.supplierName,
    required this.premises,
    required this.startsOn,
    required this.status,
    this.coveredLevels = '',
    this.places = const [],
    this.firstAmountCents,
    this.firstEveryMonths,
    this.areaM2,
    this.siteId,
    this.responsibleMemberId,
    this.contractDocumentId,
    this.fixedUntil,
    this.noticeMonths = 0,
    this.noticeDeadline,
    this.indexationNote = '',
    this.depositCents = 0,
    this.noticeGivenOn,
    this.effectiveEnd,
    this.terminationReason = '',
    this.depositDueBackCents = 0,
    this.occurrencesAfterEnd = 0,
    this.terms = const [],
    this.settlements = const [],
    this.after,
  });

  factory PremisesLease.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'premises lease');
    return PremisesLease(
      id: r.string('id'),
      revision: r.integer('revision'),
      supplierId: r.string('supplier_id'),
      supplierName: r.stringOr('supplier_name'),
      premises: r.stringOr('premises'),
      coveredLevels: r.stringOr('covered_levels'),
      places: [for (final p in r.listOrAbsent('places')) LeasePlace.fromJson(p)],
      firstAmountCents: r.intOrNull('first_amount_cents'),
      firstEveryMonths: r.intOrNull('first_every_months'),
      areaM2: r.doubleOrNull('area_m2'),
      siteId: r.stringOrNull('site_id'),
      responsibleMemberId: r.stringOrNull('responsible_member_id'),
      contractDocumentId: r.stringOrNull('contract_document_id'),
      startsOn: DateTime.parse(r.string('starts_on')),
      fixedUntil: DateTime.tryParse(r.stringOr('fixed_until')),
      noticeMonths: r.intOrNull('notice_months') ?? 0,
      noticeDeadline: DateTime.tryParse(r.stringOr('notice_deadline')),
      indexationNote: r.stringOr('indexation_note'),
      depositCents: r.intOrNull('deposit_cents') ?? 0,
      status: LeaseStatus.of(r.stringOrNull('status')),
      noticeGivenOn: DateTime.tryParse(r.stringOr('notice_given_on')),
      effectiveEnd: DateTime.tryParse(r.stringOr('effective_end')),
      terminationReason: r.stringOr('termination_reason'),
      depositDueBackCents: r.intOrNull('deposit_due_back_cents') ?? 0,
      occurrencesAfterEnd: r.intOrNull('occurrences_after_end') ?? 0,
      terms: [for (final t in r.list('terms')) LeaseTerm.fromJson(t)],
      settlements: [
        for (final x in r.list('settlements')) LeaseSettlement.fromJson(x),
      ],
      after: LeaseAfter.inAnswer(r.json),
    );
  }

  final String id;
  final int revision;
  final String supplierId;
  final String supplierName;
  final String premises;

  /// What an old lease says in words about its floors; no longer asked for.
  final String coveredLevels;

  /// The places it covers, in the order of the plan.
  final List<LeasePlace> places;

  /// What a draft keeps of its first amount and how often it is paid; null once a term says it.
  final int? firstAmountCents;
  final int? firstEveryMonths;
  final double? areaM2;

  /// #4498 -- what the lease refers to: its site, the member responsible for it and its contract document (kept by an edit).
  final String? siteId;
  final String? responsibleMemberId;
  final String? contractDocumentId;
  final DateTime startsOn;
  final DateTime? fixedUntil;
  final int noticeMonths;

  /// The last day notice can be given for the fixed term to end, or null.
  final DateTime? noticeDeadline;
  final String indexationNote;
  final int depositCents;
  final LeaseStatus status;
  final DateTime? noticeGivenOn;
  final DateTime? effectiveEnd;
  final String terminationReason;

  /// What the lessor owes back once the lease is ending.
  final int depositDueBackCents;

  /// Occurrences already presented for a date after the end.
  final int occurrencesAfterEnd;
  final List<LeaseTerm> terms;
  final List<LeaseSettlement> settlements;

  /// What ends with the change this lease is the answer to; null in every other answer and from an older server.
  final LeaseAfter? after;

  bool get terminated =>
      status == LeaseStatus.noticeGiven || status == LeaseStatus.ended;
}

/// A lease to create (no [leaseId]) or amend.
class LeaseDraft {
  const LeaseDraft({
    required this.supplierId,
    required this.premises,
    required this.startsOn,
    required this.requestId,
    this.leaseId,
    this.revision = 0,
    this.fixedUntil,
    this.noticeMonths = 0,
    this.depositCents = 0,
    this.indexationNote = '',
    this.areaM2,
    this.coveredLevels = '',
    this.places,
    this.first,
    this.responsibleMemberId,
    this.contractDocumentId,
  });

  final String? leaseId;
  final int revision;
  final String supplierId;
  final String premises;
  final DateTime startsOn;
  final DateTime? fixedUntil;
  final int noticeMonths;
  final int depositCents;
  final String indexationNote;
  final double? areaM2;
  final String coveredLevels;

  /// What it covers from now on; null leaves the places as they are.
  final List<LeasePlace>? places;

  /// The first amount a draft keeps, each part empty while it is not typed; null for a lease that runs.
  final ({int? cents, int? everyMonths})? first;
  final String? responsibleMemberId;
  final String? contractDocumentId;
  final String requestId;

  /// The same entries under the request id [id], on [lease] where the server has it already.
  LeaseDraft sentAs(String id, {PremisesLease? lease}) => LeaseDraft(
    leaseId: lease?.id ?? leaseId,
    revision: lease?.revision ?? revision,
    supplierId: supplierId,
    premises: premises,
    startsOn: startsOn,
    fixedUntil: fixedUntil,
    noticeMonths: noticeMonths,
    depositCents: depositCents,
    indexationNote: indexationNote,
    areaM2: areaM2,
    coveredLevels: coveredLevels,
    places: places,
    first: first,
    responsibleMemberId: responsibleMemberId,
    contractDocumentId: contractDocumentId,
    requestId: id,
  );

  Map<String, Object?> toPayload() => {
    'supplier_id': supplierId,
    'premises': premises,
    'starts_on': isoDay(startsOn),
    'fixed_until': fixedUntil == null ? null : isoDay(fixedUntil!),
    'notice_months': noticeMonths,
    'deposit_cents': depositCents,
    'indexation_note': indexationNote,
    'area_m2': areaM2,
    'covered_levels': coveredLevels,
    if (places case final covered?) 'places': [for (final p in covered) p.toPayload()],
    if (first case final amount?) ...{'first_amount_cents': amount.cents, 'first_every_months': amount.everyMonths},
    // a reference the lease holds is sent back as it is; its site is not sent at all (the server keeps what a save does not name)
    'responsible_member_id': ?responsibleMemberId,
    'contract_document_id': ?contractDocumentId,
  };
}

class LeaseTermCommand {
  const LeaseTermCommand({
    required this.leaseId,
    required this.revision,
    required this.kind,
    required this.amountCents,
    required this.effectiveFrom,
    required this.requestId,
    this.label = '',
    this.everyMonths = 1,
  });

  final String leaseId;
  final int revision;
  final LeaseTermKind kind;
  final String label;
  final int amountCents;
  final int everyMonths;
  final DateTime effectiveFrom;
  final String requestId;
}

class LeaseNoticeCommand {
  const LeaseNoticeCommand({
    required this.leaseId,
    required this.revision,
    required this.givenOn,
    required this.effectiveEnd,
    required this.reason,
    required this.requestId,
  });

  final String leaseId;
  final int revision;
  final DateTime givenOn;
  final DateTime effectiveEnd;
  final String reason;
  final String requestId;
}

class LeaseSettlementCommand {
  const LeaseSettlementCommand({
    required this.leaseId,
    required this.revision,
    required this.periodStart,
    required this.periodEnd,
    required this.actualCents,
    required this.dueOn,
    required this.requestId,
  });

  final String leaseId;
  final int revision;
  final DateTime periodStart;
  final DateTime periodEnd;
  final int actualCents;
  final DateTime dueOn;
  final String requestId;
}

/// The leases of one space; every write goes through an RPC.
abstract class PremisesLeaseRepository {
  Future<List<PremisesLease>> fetchLeases(String workspaceId);

  /// How the places of the lease [leaseId] are used in the week of [on], and what ends with it.
  Future<LeaseUse> placesUse(String workspaceId, String leaseId, {required DateTime on});

  /// Creates or amends a lease; returns it as the server now has it.
  Future<PremisesLease> saveLease(String workspaceId, LeaseDraft draft);

  /// Adds a term, superseding the one in force of the same kind.
  Future<PremisesLease> addTerm(String workspaceId, LeaseTermCommand command);

  /// Records notice: who, when, why, and the day the lease ends.
  Future<PremisesLease> giveNotice(
    String workspaceId,
    LeaseNoticeCommand command,
  );

  /// Settles the service charges of a period that is over: the balance
  /// against the advances is owed (one scheduled amount) or a credit.
  Future<PremisesLease> settleCharges(
    String workspaceId,
    LeaseSettlementCommand command,
  );
}
