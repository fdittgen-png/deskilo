// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2569 — the premises lease the demo space holds as tenant: the nine-year
// commercial lease of the premises in Pézenas, its rent and its service
// charge advance. The rent matches the scheduled expense of the demo year.
// It covers three rooms of the plan; the garage and the annex are not part of it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../features/money/domain/lease_commitment.dart';
import '../../../features/money/domain/premises_lease.dart';
import '../data/lease_commitment_repository.dart';
import '../data/premises_lease_repository.dart';
import '../demo_names.dart';
import 'demo_room_seed.dart';
import 'demo_space_seed.dart' show DemoSpace;

/// The rooms the lease of the premises covers from the day [starts]: the studio, the open room and the room everybody
/// shares, each with the name it has on the plan the Demo opens with.
List<LeasePlace> _leasedRooms(DateTime starts) => [
  for (final (id, floor, name) in [
    (DemoSpace.studio, DemoName.firstFloor, 'Studio'),
    (DemoSpace.mainRoom, DemoName.groundFloor, DemoNames.of(DemoName.mainRoom)),
    (DemoSpace.meetingRoom, DemoName.firstFloor, 'Meeting room'),
  ])
    LeasePlace(kind: 'office', id: id, name: name, path: [DemoNames.of(floor), name], from: starts),
];

/// The lease the reference business holds as tenant.
FakePremisesLeaseRepository seedDemoLease(DateTime now) {
  final starts = DateTime(now.year - 1, 7);
  final months = (now.year - starts.year) * 12 + now.month - starts.month + 1;
  return FakePremisesLeaseRepository([
    PremisesLease(
      id: 'demo-lease-premises',
      revision: 3,
      supplierId: 'demo-supplier-landlord',
      supplierName: 'SCI Les Remparts',
      premises: '4 rue de la Foire, 34120 Pézenas',
      places: _leasedRooms(starts),
      areaM2: 142.5,
      startsOn: starts,
      fixedUntil: DateTime(starts.year + 9, 6, 30),
      noticeMonths: 6,
      noticeDeadline: DateTime(starts.year + 8, 12, 31),
      indexationNote: 'ILC, each 1 July',
      depositCents: 444000,
      status: LeaseStatus.active,
      terms: [
        LeaseTerm(
          id: 'demo-term-rent',
          kind: LeaseTermKind.rent,
          amountCents: 222000,
          effectiveFrom: starts,
          occurrencesDone: months,
        ),
        LeaseTerm(
          id: 'demo-term-charges',
          kind: LeaseTermKind.serviceChargeAdvance,
          amountCents: demoServiceChargeCents,
          effectiveFrom: starts,
          occurrencesDone: months,
        ),
      ],
    ),
  ]);
}

/// What the demo lease and the rented studio expect, one occurrence a month
/// per term from its start to this month, each generated from its schedule:
///
///   * the rent: the older months matched by the lessor's bills, this month
///     still expected. Last month's bill already carries the July indexation
///     the lease does not state yet: the occurrence is matched in full and
///     the 30.00 left on the bill line is a difference waiting to be
///     accepted;
///   * the service charge advance (#3794): the second line of the same
///     bills, matched in full, this month still expected;
///   * the studio rented from January (demo_room_seed.dart): matched by the
///     bills of its lessor, this month still expected.
FakeLeaseCommitmentRepository seedDemoCommitments(DateTime now) {
  final starts = DateTime(now.year - 1, 7);
  final months = (now.year - starts.year) * 12 + now.month - starts.month + 1;
  final lease = <CommitmentOccurrence>[];
  for (var k = months - 1; k >= 0; k--) {
    final due = DateTime(starts.year, starts.month + k);
    final matched = k < months - 1;
    final indexed = k == months - 2;
    final reference = 'LOY-${yearMonth(due.year, due.month)}';
    lease
      ..add(
        _occurrence('demo-occ-$k', due, 222000, 'demo-term-rent', [
          if (matched)
            CommitmentMatch(
              id: 'demo-match-seed-$k',
              purchaseId: 'demo-bill-rent-$k',
              lineNo: 1,
              allocatedCents: 222000,
              reference: reference,
              lineGrossCents: indexed ? 225000 : 222000,
              lineUnallocatedCents: indexed ? 3000 : 0,
            ),
        ]),
      )
      ..add(
        _occurrence(
          'demo-occ-charges-$k',
          due,
          demoServiceChargeCents,
          'demo-term-charges',
          [
            if (matched)
              CommitmentMatch(
                id: 'demo-match-charges-$k',
                purchaseId: 'demo-bill-rent-$k',
                lineNo: 2,
                allocatedCents: demoServiceChargeCents,
                reference: reference,
                lineGrossCents: demoServiceChargeCents,
              ),
          ],
        ),
      );
  }
  final studio = _studioOccurrences(now);
  final phone = [
    _occurrence('demo-occ-phone', DateTime(now.year, now.month), demoPhoneContractCents, null, []),
    for (var k = 1; k <= demoPhoneMatchedMonths; k++)
      _occurrence('demo-occ-phone-$k', DateTime(now.year, now.month - k), demoPhoneContractCents, null, [
        CommitmentMatch(
          id: 'demo-match-phone-$k',
          purchaseId: 'demo-bill-phone-$k',
          lineNo: 1,
          allocatedCents: demoPhoneContractCents,
          reference: demoPhoneBillReference(DateTime(now.year, now.month - k)),
          lineGrossCents: demoPhoneContractCents,
        ),
      ]),
  ];
  return FakeLeaseCommitmentRepository(
    {'demo-lease-premises': lease, demoStudioRentalId: studio, demoPhoneContractId: phone},
    {
      for (final o in lease) o.id: o.termId!,
      for (final o in studio) o.id: demoStudioRentalId,
      for (final o in phone) o.id: demoPhoneContractId,
    },
  )..businessContracts.add((
    id: demoPhoneContractId,
    amountCents: demoPhoneContractCents,
    unit: 'month',
    every: 1,
    first: DateTime(now.year, now.month - demoPhoneMatchedMonths),
    endsOn: null,
  ));
}

/// #5203 -- the telephone and internet the business pays Opale Télécom itself, 47.90 a month for three months: a
/// contract of the space, its own contract. This month's occurrence is expected; the approved bill of the same
/// supplier (demo_purchase_bills_seed.dart) is matched to it from its commitments; those before have theirs
/// (demo_purchase_history_seed.dart).
const demoPhoneContractId = 'demo-contract-phone';

/// How many months before this one the telephone contract began: each is matched to its bill.
const demoPhoneMatchedMonths = 3;

/// The number the supplier's bill of the telephone period due on [due] carries.
String demoPhoneBillReference(DateTime due) => 'TEL-${yearMonth(due.year, due.month)}';

/// The telephone contract's amount, a month.
const demoPhoneContractCents = 4790;

/// The service charge advance of the demo lease, a month.
const demoServiceChargeCents = 15000;

CommitmentOccurrence _occurrence(
  String id,
  DateTime due,
  int cents,
  String? term,
  List<CommitmentMatch> matches,
) => CommitmentOccurrence(
  id: id,
  dueOn: due,
  expectedCents: cents,
  matchedCents: matches.fold(0, (s, m) => s + m.allocatedCents),
  termId: term,
  matches: matches,
);

/// The studio's occurrences (#3794): one a month from January, the months
/// before this one matched by the bill of the same month
/// (demo_purchase_history_seed.dart), this month still expected.
List<CommitmentOccurrence> _studioOccurrences(DateTime now) => [
  for (var month = now.month; month >= 1; month--)
    _occurrence(
      'demo-occ-studio-$month',
      DateTime(now.year, month),
      demoStudioRentCents,
      null,
      [
        if (month < now.month)
          CommitmentMatch(
            id: 'demo-match-studio-$month',
            purchaseId: 'demo-bill-studio-$month',
            lineNo: 1,
            allocatedCents: demoStudioRentCents,
            reference: 'IM-${yearMonth(now.year, month)}',
            lineGrossCents: demoStudioRentCents,
          ),
      ],
    ),
];
