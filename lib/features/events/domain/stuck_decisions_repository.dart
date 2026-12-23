// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Charges and payments recorded for people without an account that nobody
// else is going to answer, so they were never booked.

/// What was never booked for one person, as it stood when it was read.
class StuckDecision {
  const StuckDecision({
    required this.memberId,
    required this.charges,
    required this.chargesMinor,
    required this.payments,
    required this.paymentsMinor,
    required this.revision,
  });

  /// The person it was recorded for.
  final String memberId;

  /// How many charges wait, and their amount in minor units.
  final int charges;
  final int chargesMinor;

  /// How many payments wait, and their amount in minor units.
  final int payments;
  final int paymentsMinor;

  /// Names exactly these requests and amounts; the decision sends it back.
  final String revision;
}

/// What became of it.
class StuckSettlement {
  const StuckSettlement({required this.settled, required this.stayed, required this.waitsFor});

  /// How many charges and payments were booked or dropped.
  final int settled;

  /// How many of the person still wait, as far as the reader may see them:
  /// their rule asks for an answer the reader could not give.
  final int stayed;

  /// The names of the people they wait for, as far as the reader may see them.
  final List<String> waitsFor;
}

/// Reads what was never booked, and books or drops it on a person's word.
abstract interface class StuckDecisionsRepository {
  /// What waits in [workspaceId] that the reader may decide, one entry per
  /// person.
  Future<List<StuckDecision>> fetchStuckDecisions(String workspaceId);

  /// Books or drops all of [seen]; refused with DK409 (`DkCode.dk409`) when it
  /// changed since it was read. The same [requestId] is done once.
  Future<StuckSettlement> settleStuckDecision(
    String workspaceId,
    StuckDecision seen, {
    required bool book,
    required String requestId,
  });
}
