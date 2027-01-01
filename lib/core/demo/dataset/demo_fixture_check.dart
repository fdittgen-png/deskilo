// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1374 / #4718 -- what is wrong with a seeded session, said at build time rather than on a visitor's screen.
import '../data/demo_money.dart';
import '../data/floor_plan_repository.dart';
import '../data/reservation_repository.dart';
import '../data/workspace_repository.dart';
import '../demo_invoice_names.dart';
import '../demo_spaces.dart' show demoHasPlaces;

/// What is wrong with a seeded session, or nothing.
///
/// A fixture that points at a member or a seat that does not exist looks
/// fine until a screen opens it, so the session says so at build time
/// rather than on a visitor's screen (#1374).
List<String> validateDemoFixture({
  required FakeWorkspaceRepository workspaces,
  required FakeFloorPlanRepository plan,
  required FakeReservationRepository reservations,
  required DemoMoney money,
  // the customers who are no members: an invoice may be theirs, a booked place never is
  Set<String> customerIds = const {},
}) {
  final problems = <String>[];
  final memberIds = {
    workspaces.myMember.id,
    for (final m in workspaces.otherMembers) m.id,
  };
  final seatIds = {for (final s in plan.seats) s.id};
  // #1566 — the set above is what a duplicate hides behind: two seats
  // with one id read as one seat here and as one seat everywhere else
  // (the occupancy map, the conflict predicate), so a booking on either
  // fills both. Count before the set, and NAME the ids that collided.
  if (seatIds.length != plan.seats.length) {
    final seen = <String>{};
    final duplicates = <String>{
      for (final s in plan.seats)
        if (!seen.add(s.id)) s.id,
    };
    problems.add(
      'the plan has ${plan.seats.length} seats but '
      '${seatIds.length} distinct ids — ${duplicates.join(', ')} '
      'name more than one seat',
    );
  }

  for (final reservation in reservations.reservations) {
    if (!memberIds.contains(reservation.memberId)) {
      problems.add(
        'reservation ${reservation.id}: no member '
        '${reservation.memberId}',
      );
    }
    if (reservation.seatId != null && !seatIds.contains(reservation.seatId)) {
      problems.add(
        'reservation ${reservation.id}: no seat '
        '${reservation.seatId}',
      );
    }
    if (!reservation.endsAt.isAfter(reservation.startsAt)) {
      problems.add('reservation ${reservation.id}: ends before it starts');
    }
  }
  for (final invoice in money.invoices) {
    if (!memberIds.contains(invoice.memberId) && !customerIds.contains(invoice.memberId)) {
      problems.add('invoice ${invoice.number}: no member ${invoice.memberId}');
    }
    problems.addAll(invoiceNameProblems(invoice, workspaces.memberNames));
    // A credit note is negative by nature, and names what it corrects or credits.
    final creditNote =
        invoice.totalCents < 0 && (invoice.replacesInvoiceId ?? invoice.creditOfInvoiceId) != null;
    if (invoice.totalCents <= 0 && !creditNote) {
      problems.add('invoice ${invoice.number}: nothing to pay');
    }
  }
  if (plan.seats.isEmpty && demoHasPlaces(workspaces)) {
    problems.add('the plan has no seat to book');
  }
  if (memberIds.length < 2) problems.add('a space of one is not a space');
  return [...problems, ..._demoIssuingProblems(workspaces, money)];
}

/// #4833 -- what a document the space issues would get wrong: lines of no
/// statement of its own (#4944), a party the
/// session does not name (the test fake's placeholders would be printed), or
/// an invoice its own legal-identity page forbids (registered for VAT, with
/// no default rate in force).
List<String> _demoIssuingProblems(
  FakeWorkspaceRepository workspaces,
  DemoMoney money,
) {
  final parties = money.invoiceQueries.buyers;
  final seller = parties.seller?.call();
  return [
    // #4944 -- without its own statements a space bills the test fake's.
    if (money.accountQueries.statementSource == null)
      'no statement source: its members would be billed the test fixture\'s subscription and overage',
    if (seller == null)
      'no seller: its documents would name the test fixture\'s space and member',
    if (parties.of == null)
      'no buyer: its invoices would name the test fixture\'s customer',
    if (seller != null &&
        seller.chargesVat &&
        seller.issuesInvoices &&
        !money.vatRates.any((r) => r.active && r.isDefault))
      '${seller.name} charges VAT and issues invoices with no default rate in force',
  ];
}
