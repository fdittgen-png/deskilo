// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4352 / #4733 -- how a practitioner works for the business: dated engagements, several at once (the owner's clarification
// of 12 Dec). The same person may be the owner, an employee, an independent contractor or supplied by another business,
// each from one day to another, and two kinds may run at the same time; two engagements of one kind never overlap. An
// employee names a member of the business, a contractor or a supplied practitioner one of its suppliers. A practitioner
// kept from before has one engagement "not stated" (1184), and one without any reads the same. The server keeps them and
// decides every rule (1184); these are the rules a sheet checks before it asks.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show JsonReader, isoDay;
import 'package:meta/meta.dart';

/// The kind of an engagement, as the server names it ([wire]). [unknown] is a kind this app does not know: shown as not
/// stated, never acted on.
enum EngagementKind {
  owner('owner'),
  employee('employee'),
  contractor('contractor'),
  supplied('supplied'),
  unstated('unstated'),
  unknown('');

  const EngagementKind(this.wire);

  final String wire;

  static EngagementKind of(String? wire) =>
      values.where((k) => k != unknown && k.wire == wire).firstOrNull ??
      unknown;

  /// The kinds a person may add: "not stated" is what a practitioner kept from before has, never a choice.
  static const List<EngagementKind> choices = [
    owner,
    employee,
    contractor,
    supplied,
  ];

  /// Whether the engagement names a member of the business.
  bool get namesMember => this == employee;

  /// Whether the engagement names a supplier of the business.
  bool get namesSupplier => this == contractor || this == supplied;

  /// Whether it says how the person works ([unstated] and [unknown] do not).
  bool get stated => choices.contains(this);
}

/// One engagement of a practitioner, as the reader answers it (session_practitioner_engagements_v1): [memberId] and
/// [employed] only to whoever reads the pay, [supplierId] and [supplierName] only to whoever manages the purchases.
@immutable
class PractitionerEngagement {
  const PractitionerEngagement({
    required this.id,
    required this.practitionerId,
    required this.kind,
    this.validFrom,
    this.validUntil,
    this.memberId,
    this.employed,
    this.supplierId,
    this.supplierName,
    this.serviceIds = const {},
  });

  factory PractitionerEngagement.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'practitioner engagement');
    final employment = r.objectOrNull('employment');
    return PractitionerEngagement(
      id: r.string('id'),
      practitionerId: r.string('practitioner_id'),
      kind: EngagementKind.of(r.stringOrNull('kind')),
      validFrom: _day(r.stringOrNull('valid_from')),
      validUntil: _day(r.stringOrNull('valid_until')),
      memberId: r.stringOrNull('member_id'),
      employed: employment?.isTrue('employed'),
      supplierId: r.stringOrNull('supplier_id'),
      supplierName: r.stringOrNull('supplier_name'),
      serviceIds: {...r.strings('service_ids')},
    );
  }

  final String id;
  final String practitionerId;
  final EngagementKind kind;

  /// The first day (none: a practitioner kept from before, whose start is not known).
  final DateTime? validFrom;

  /// The day it no longer runs (exclusive); none: it goes on.
  final DateTime? validUntil;
  final String? memberId;

  /// The employment record of the member, read with the pay right: whether the business records the member as employed.
  final bool? employed;
  final String? supplierId;
  final String? supplierName;

  /// The services the person gives under this engagement; none named: every service they give.
  final Set<String> serviceIds;

  /// Whether a session of [serviceId] may be given under it.
  bool covers(String serviceId) => serviceIds.isEmpty || serviceIds.contains(serviceId);

  /// Whether it runs on [day] (a date).
  bool runsOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return (validFrom == null || !d.isBefore(validFrom!)) &&
        (validUntil == null || d.isBefore(validUntil!));
  }

  /// Whether it has ended by [day]: it no longer runs, and it will not.
  bool endedBy(DateTime day) =>
      validUntil != null &&
      !DateTime(day.year, day.month, day.day).isBefore(validUntil!);
}

DateTime? _day(String? iso) {
  if (iso == null) return null;
  final d = DateTime.parse(iso);
  return DateTime(d.year, d.month, d.day);
}

/// An engagement a sheet adds: its kind, its first day, its end if known, and the member or supplier it names.
@immutable
class EngagementDraft {
  const EngagementDraft({
    required this.kind,
    required this.validFrom,
    this.validUntil,
    this.memberId,
    this.supplierId,
    this.serviceIds = const {},
  });

  final EngagementKind kind;
  final DateTime validFrom;
  final DateTime? validUntil;
  final String? memberId;
  final String? supplierId;

  /// The services it covers, among those the practitioner gives; none chosen covers them all.
  final Set<String> serviceIds;

  Map<String, Object?> toJson() => {
    'kind': kind.wire,
    'valid_from': isoDay(validFrom),
    if (validUntil != null) 'valid_until': isoDay(validUntil!),
    if (kind.namesMember) 'member_id': memberId,
    if (kind.namesSupplier) 'supplier_id': supplierId,
    if (serviceIds.isNotEmpty) 'service_ids': [...serviceIds],
  };
}

/// What a sheet changes of a practitioner's engagements: those it ends (by id, on the day given) and those it adds. An
/// engagement neither names is kept as it is.
@immutable
class EngagementChanges {
  const EngagementChanges({this.ended = const {}, this.added = const []});

  /// The engagements ended, by id: the day each no longer runs.
  final Map<String, DateTime> ended;
  final List<EngagementDraft> added;

  bool get isEmpty => ended.isEmpty && added.isEmpty;

  /// As the practitioner's save sends it (`p_engagements`, 1184): the ends first, then the additions.
  List<Map<String, Object?>> toJson() => [
    for (final e in ended.entries)
      {'id': e.key, 'valid_until': isoDay(e.value)},
    for (final a in added) a.toJson(),
  ];
}

/// What can be wrong with an engagement a person adds, before it is sent.
enum EngagementProblem {
  /// An employee without a member, or a contractor or a supplied practitioner without a supplier.
  linkMissing,

  /// It ends on or before the day it starts.
  endNotAfterStart,

  /// It meets another engagement of the same kind.
  overlap,
}

/// The rules of an engagement a sheet adds, against the engagements the practitioner keeps ([held], with the ends the
/// sheet already set in [ended]) and those the sheet adds before it ([others]). Half-open: one ending on a day and the
/// next starting that day do not meet.
EngagementProblem? engagementProblem(
  EngagementDraft draft, {
  List<PractitionerEngagement> held = const [],
  Map<String, DateTime> ended = const {},
  List<EngagementDraft> others = const [],
}) {
  if ((draft.kind.namesMember && draft.memberId == null) ||
      (draft.kind.namesSupplier && draft.supplierId == null)) {
    return EngagementProblem.linkMissing;
  }
  if (draft.validUntil != null && !draft.validUntil!.isAfter(draft.validFrom)) {
    return EngagementProblem.endNotAfterStart;
  }
  bool meets(DateTime? from, DateTime? until) =>
      (until == null || draft.validFrom.isBefore(until)) &&
      (draft.validUntil == null ||
          from == null ||
          from.isBefore(draft.validUntil!));
  final clash =
      held.any(
        (e) =>
            e.kind == draft.kind &&
            meets(e.validFrom, ended[e.id] ?? e.validUntil),
      ) ||
      others.any(
        (o) => o.kind == draft.kind && meets(o.validFrom, o.validUntil),
      );
  return clash ? EngagementProblem.overlap : null;
}

/// Why a kind cannot be chosen in this business, or null when it can: a contractor and a supplied practitioner name a
/// supplier, which needs the purchases.
enum EngagementKindBlock { purchasesOff }

EngagementKindBlock? engagementKindBlock(
  EngagementKind kind, {
  required bool purchasesOn,
}) => kind.namesSupplier && !purchasesOn
    ? EngagementKindBlock.purchasesOff
    : null;

/// The port the sheet reads through. A refusal is the server's (DKN01: no right to read the practitioners).
abstract interface class PractitionerEngagementReader {
  /// The engagements of [practitionerId], by their first day ("not stated" first).
  Future<List<PractitionerEngagement>> engagements(
    String workspaceId,
    String practitionerId,
  );
}
