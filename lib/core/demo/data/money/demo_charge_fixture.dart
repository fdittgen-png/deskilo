// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4944 -- the Demo's one charge fixture: per business, what its members owe
// in a month. The statement, the invoicing overview's "Invoice N members", the
// wizard's review, the preview lines and the issued document all derive from
// the member's own statement (demo_member_statement.dart) and the period's
// ledger, and the statement asks here whether the member holds a contract.
// The test fake's canned statement (DemoMoney.statement) answers only a
// session without a statement source, which the fixture check refuses for
// every Demo space.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../demo_space_ids.dart';

/// The businesses of the Demo that sell no places: the practice, the
/// freelancer, the shop, the studio and its tenant's own business. Nobody there holds a subscription, and
/// nobody (the owner least of all) owes anything merely for being a member: a
/// member owes only the charges the ledger holds for the month (a service, a
/// package, an adjustment). Every other space is a coworking, whose members
/// hold a subscription at their percentage's fee band, with the overage beyond
/// its half-days, besides those charges.
const _ledgerChargesOnly = {
  demoPracticeSpaceId,
  demoFreelancerSpaceId,
  demoShopSpaceId,
  demoStudioSpaceId,
  demoPilatesSpaceId,
};

/// Whether a member of the space [workspaceId] holds a subscription in
/// [period]: only in a coworking, with a [subscriptionPct] above 0 (the
/// server's full default for a member it does not know), from the month they
/// joined ([joinedAt]).
bool demoHoldsSubscription(
  String workspaceId,
  String period, {
  int subscriptionPct = 100,
  DateTime? joinedAt,
}) =>
    !_ledgerChargesOnly.contains(workspaceId) &&
    subscriptionPct > 0 &&
    (joinedAt == null ||
        period.compareTo(yearMonth(joinedAt.year, joinedAt.month)) >= 0);
