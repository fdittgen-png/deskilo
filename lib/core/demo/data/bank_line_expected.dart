// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5203 -- what the Demo's contracts expect a debit to be, by the server's
// rule (bank_statement_lines_v1, 'expected_candidates'): for a debit still
// open that carries nothing, the occurrences matched to no bill, of a
// supplier the line names by its IBAN or its name (folded), due within the
// matching window; the debit's amount alone first, then summed with another
// of the same supplier, then the others with their difference.
import '../../../features/money/domain/bank/bank_records.dart';
import '../../../features/money/domain/lease_commitment.dart';
import '../../text/collation.dart';
import '../demo_space_stores.dart';
import 'bank_statement_demo_seed.dart' show DemoBankLinePairs;
import 'lease_commitment_repository.dart';
import 'premises_lease_repository.dart';

/// One occurrence a contract still expects, and the IBAN of its supplier on file ('' when none).
typedef DemoExpected = ({ExpectedOccurrence occurrence, String iban});

/// The proposals of what the contracts expect over the Demo's bank repository.
mixin DemoBankLineExpected on DemoBankLinePairs {
  /// The occurrences the space's contracts expect and no bill is matched to; null where the space has none.
  List<DemoExpected> Function()? openExpected;

  /// [l] with what a contract expects it could be, when it is a debit still open that carries nothing.
  StoredBankLine withExpectedCandidates(StoredBankLine l) {
    final open = openExpected;
    if (open == null ||
        l.isMoneyIn ||
        l.status != BankLineStatus.open ||
        l.payments.isNotEmpty ||
        l.invoiceId != null ||
        l.lineBill != null) {
      return l;
    }
    return l.copyWith(expectedCandidates: demoExpectedFor(l, open(), windowDays: pairWindowDays));
  }
}

/// What of [open] the debit [line] could be, in the server's order.
List<ExpectedOccurrence> demoExpectedFor(StoredBankLine line, List<DemoExpected> open, {required int windowDays}) {
  final debit = -line.amountCents;
  final name = foldForSearch(line.counterpartyName.trim());
  final named = [
    for (final e in open)
      if (e.occurrence.dueOn.difference(line.valueDate).inDays.abs() <= windowDays)
        if (e.iban.isNotEmpty && e.iban == line.counterpartyIban)
          (e.occurrence, ExpectedNamedBy.iban)
        else if (name.isNotEmpty && foldForSearch(e.occurrence.supplier.trim()) == name)
          (e.occurrence, ExpectedNamedBy.name),
  ];
  int days(ExpectedOccurrence a, DateTime b) => a.dueOn.difference(b).inDays.abs();
  final ranked = [
    for (final (o, by) in named)
      () {
        final partners = [
          for (final (p, _) in named)
            if (o.amountCents != debit &&
                p.id != o.id &&
                p.supplierId == o.supplierId &&
                o.amountCents + p.amountCents == debit)
              p,
        ]..sort((a, b) {
            final d = days(a, o.dueOn).compareTo(days(b, o.dueOn));
            return d != 0 ? d : a.id.compareTo(b.id);
          });
        final fit = o.amountCents == debit
            ? ExpectedFit.exact
            : (partners.isEmpty ? ExpectedFit.differs : ExpectedFit.sum);
        final e = ExpectedOccurrence(
          id: o.id,
          dueOn: o.dueOn,
          amountCents: o.amountCents,
          supplierId: o.supplierId,
          supplier: o.supplier,
          termKind: o.termKind,
          label: o.label,
          namedBy: by,
          fit: fit,
          differenceCents: debit - o.amountCents,
        );
        return partners.isEmpty ? e : e.withPartner(partners.first);
      }(),
  ];
  return ranked
    ..sort((a, b) {
      for (final d in [
        a.fit.index.compareTo(b.fit.index),
        a.differenceCents.abs().compareTo(b.differenceCents.abs()),
        days(a, line.valueDate).compareTo(days(b, line.valueDate)),
      ]) {
        if (d != 0) return d;
      }
      return a.id.compareTo(b.id);
    });
}

/// The Demo space's leases as what they expect: each occurrence matched to no bill, of the lease's lessor, named by
/// the lease's term.
List<DemoExpected> demoLeaseExpected(FakePremisesLeaseRepository leases, FakeLeaseCommitmentRepository commitments) => [
  for (final lease in leases.leases)
    for (final o in commitments.occurrencesByLease[lease.id] ?? const <CommitmentOccurrence>[])
      if (o.matchedCents == 0 && !commitments.rejected.contains(o.id))
        (
          occurrence: ExpectedOccurrence(
            id: o.id,
            dueOn: DateTime.utc(o.dueOn.year, o.dueOn.month, o.dueOn.day),
            amountCents: o.expectedCents,
            supplierId: lease.supplierId,
            supplier: lease.supplierName,
            termKind: lease.terms.where((t) => t.id == o.termId).firstOrNull?.kind,
          ),
          iban: '',
        ),
];

/// #5203 -- the space's bank reads what its leases expect.
extension DemoExpectedWiring on DemoSpaceStores {
  void wireDemoExpected() =>
      bank.openExpected = () => demoLeaseExpected(figures.contracts.lease, figures.commitments);
}
