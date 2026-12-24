// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The periods of a lease in the Demo, on the days and at the amounts of supabase/tests/database/
// 1364_recurring_cost_dates.sql: a rent from 31 January, another from 15 March, and the end of the lease on 30 April.
import 'package:deskilo/core/demo/data/demo_lease_periods.dart';
import 'package:deskilo/core/demo/data/lease_commitment_repository.dart';
import 'package:deskilo/core/demo/data/premises_lease_repository.dart';
import 'package:deskilo/features/money/domain/lease_commitment.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeLeaseCommitmentRepository periods;
  late FakePremisesLeaseRepository leases;
  late PremisesLease lease;

  /// The periods of the lease, oldest first, as month-day=cents.
  List<String> listed() => [
    for (final o in [...?periods.occurrencesByLease[lease.id]].reversed)
      '${o.dueOn.month}-${o.dueOn.day}=${o.expectedCents}',
  ];

  /// The rent of [cents] from [from] on.
  Future<void> rent(int cents, DateTime from) async => lease = await leases.addTerm(
    'ws',
    LeaseTermCommand(
      leaseId: lease.id,
      revision: lease.revision,
      kind: LeaseTermKind.rent,
      amountCents: cents,
      effectiveFrom: from,
      requestId: 'rent-$cents',
    ),
  );

  setUp(() async {
    periods = FakeLeaseCommitmentRepository();
    leases = FakePremisesLeaseRepository()
      ..periods = DemoLeasePeriods(periods, clock: () => DateTime(2026, 5, 20, 14));
    lease = await leases.saveLease(
      'ws',
      LeaseDraft(supplierId: 's', premises: 'Shop', startsOn: DateTime(2026, 1, 31), requestId: 'lease'),
    );
    await rent(1000, DateTime(2026, 1, 31));
  });

  test('a rent from the 31st has its periods up to today on the right days', () {
    expect(listed(), ['1-31=1000', '2-28=1000', '3-31=1000', '4-30=1000']);
    expect(lease.terms.single.occurrencesDone, 4);
  });

  test('a new rent from a past day replaces the open periods and leaves the matched one', () async {
    final march = periods.occurrencesByLease[lease.id]!.firstWhere((o) => o.dueOn.month == 3);
    await periods.matchCommitments(
      'ws',
      CommitmentMatchCommand(
        purchaseId: 'bill',
        revision: 1,
        allocations: [CommitmentAllocation(occurrenceId: march.id, lineNo: 1, cents: 1000)],
        requestId: 'match',
      ),
    );
    await rent(1100, DateTime(2026, 3, 15));
    expect(listed(), ['1-31=1000', '2-28=1000', '3-15=1100', '3-31=1000', '4-15=1100', '5-15=1100']);
    expect([for (final t in lease.terms) t.occurrencesDone], [3, 3]);

    // the same request again answers the same and writes nothing
    final again = await leases.addTerm(
      'ws',
      LeaseTermCommand(
        leaseId: lease.id,
        revision: 1,
        kind: LeaseTermKind.rent,
        amountCents: 1100,
        effectiveFrom: DateTime(2026, 3, 15),
        requestId: 'rent-1100',
      ),
    );
    expect(again.revision, lease.revision);
    expect(listed(), hasLength(6));
  });

  test('a lease that ended before today expects nothing after its last day', () async {
    lease = await leases.giveNotice(
      'ws',
      LeaseNoticeCommand(
        leaseId: lease.id,
        revision: lease.revision,
        givenOn: DateTime(2026, 2),
        effectiveEnd: DateTime(2026, 3, 30),
        reason: 'moved',
        requestId: 'notice',
      ),
    );
    expect(listed(), ['1-31=1000', '2-28=1000']);
  });

  test('a new rent the lease refuses leaves its periods', () async {
    await expectLater(rent(1100, DateTime(2026, 1, 31)), throwsStateError);
    expect(listed(), ['1-31=1000', '2-28=1000', '3-31=1000', '4-30=1000']);
  });
}
