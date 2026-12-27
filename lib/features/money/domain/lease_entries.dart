// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person has typed of a lease so far, what is missing or wrong in it at each step, and the draft it makes.
import 'package:meta/meta.dart';

import 'lease_places.dart';
import 'premises_lease.dart';

/// The steps a lease is recorded in.
enum LeaseStep { premises, places, start }

/// Something a lease lacks or has wrong, with the step that asks for it and the field it stands at.
enum LeaseProblem {
  noLessor(LeaseStep.premises, 'lessor'),
  noPremises(LeaseStep.premises, 'premises'),
  noticeMonths(LeaseStep.premises, 'notice-months'),
  deposit(LeaseStep.premises, 'deposit'),
  area(LeaseStep.premises, 'area'),
  noStart(LeaseStep.start, 'starts'),
  endsBeforeStart(LeaseStep.start, 'until'),
  amount(LeaseStep.start, 'amount');

  const LeaseProblem(this.step, this.field);

  final LeaseStep step;
  final String field;
}

/// The entries of a lease as they are read from the form. A number that cannot be read is null, or said by its own flag where
/// nothing typed is right too.
@immutable
class LeaseEntries {
  const LeaseEntries({
    required this.supplierId,
    required this.premises,
    required this.noticeMonths,
    required this.depositCents,
    required this.areaM2,
    required this.areaReadable,
    required this.indexationNote,
    required this.startsOn,
    required this.fixedUntil,
    required this.places,
    required this.amountTyped,
    required this.amountCents,
    required this.everyMonths,
  });

  final String? supplierId;
  final String premises;
  final int? noticeMonths;
  final int? depositCents;
  final double? areaM2;
  final bool areaReadable;
  final String indexationNote;
  final DateTime? startsOn;
  final DateTime? fixedUntil;
  final List<LeasePlace> places;
  final bool amountTyped;
  final int? amountCents;
  final int everyMonths;

  /// What stands in the way of saving, in the order of the steps. The first amount may be missing until the lease is to run
  /// ([activating]); one that is typed has to be right at any time.
  List<LeaseProblem> problems({required bool activating}) => [
    if (supplierId == null) LeaseProblem.noLessor,
    if (premises.isEmpty) LeaseProblem.noPremises,
    if (noticeMonths == null || noticeMonths! < 0) LeaseProblem.noticeMonths,
    if (depositCents == null || depositCents! < 0) LeaseProblem.deposit,
    if (!areaReadable) LeaseProblem.area,
    if (startsOn == null) LeaseProblem.noStart,
    if (startsOn case final start? when fixedUntil?.isBefore(start) ?? false) LeaseProblem.endsBeforeStart,
    if ((activating || amountTyped) && (amountCents ?? 0) <= 0) LeaseProblem.amount,
  ];

  /// The draft to send once [problems] is empty. It amends [lease] where there is one, and sends back what the form does not
  /// ask for; the first amount goes along only while the lease does not run.
  LeaseDraft draft(PremisesLease? lease) => LeaseDraft(
    leaseId: lease?.id,
    revision: lease?.revision ?? 0,
    supplierId: supplierId!,
    premises: premises,
    startsOn: startsOn!,
    fixedUntil: fixedUntil,
    noticeMonths: noticeMonths!,
    depositCents: depositCents!,
    indexationNote: indexationNote,
    areaM2: areaM2,
    coveredLevels: lease?.coveredLevels ?? '',
    places: places,
    first: lease == null || lease.status == LeaseStatus.draft
        ? (cents: amountCents, everyMonths: amountCents == null ? null : everyMonths)
        : null,
    responsibleMemberId: lease?.responsibleMemberId,
    contractDocumentId: lease?.contractDocumentId,
    requestId: '',
  );
}
