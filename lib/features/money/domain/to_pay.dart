// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the space owes for its purchases, in two lists: what is still to pay and what is paid.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'purchase_obligation.dart';

/// Which of the two lists is asked for. A held purchase stands among the open ones; a cancelled one in neither.
enum ToPayList {
  /// Something is left: the oldest due date first, those without one last.
  open('open'),

  /// Nothing is left: the last paid first.
  paid('paid');

  const ToPayList(this.wire);

  /// The server's word for the list.
  final String wire;
}

/// Where the next page starts: the values the list is sorted by, as the last row shown has them.
typedef ToPayCursor = ({String? day, String created, String id});

/// What is asked for: one [list], of one [kind] of creditor or of one supplier when they are named.
typedef ToPayQuestion = ({ToPayList list, CreditorKind? kind, String? supplierId});

/// What every open purchase of one kind of creditor and one currency leaves to pay, also of those on no page yet.
class ToPayTotal {
  const ToPayTotal({required this.kind, required this.currency, required this.count, this.remainingCents, this.heldCents});

  /// Reads one total of the server; a missing sum stays unknown.
  factory ToPayTotal.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'to pay total');
    return ToPayTotal(
      kind: CreditorKind.of(r.string('creditor_kind')),
      currency: r.string('currency'),
      count: r.integer('count'),
      remainingCents: r.intOrNull('remaining_cents'),
      heldCents: r.intOrNull('held_cents'),
    );
  }

  final CreditorKind kind;
  final String currency;

  /// How many purchases it sums.
  final int count;

  /// What is left of them; null when the amount of one is not known.
  final int? remainingCents;

  /// The part of it that is on hold.
  final int? heldCents;
}

/// A part of one of the lists, from its start or from a cursor on.
class ToPayPage {
  const ToPayPage({required this.rows, this.next, this.totals = const []});

  /// Reads a page of the server.
  factory ToPayPage.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase_payables_page_v2');
    final next = r.objectOrNull('next');
    return ToPayPage(
      rows: [for (final row in r.list('rows')) PayableRow.fromJson(row)],
      next: next == null ? null : (day: next.stringOrNull('day'), created: next.string('created'), id: next.string('id')),
      totals: r.raw('totals') is! List ? const [] : [for (final t in r.list('totals')) ToPayTotal.fromJson(t)],
    );
  }

  final List<PayableRow> rows;

  /// Where the list goes on; null when it ends here.
  final ToPayCursor? next;

  /// The totals of the open list; none on the paid one.
  final List<ToPayTotal> totals;
}

/// Reads the two lists a page at a time.
abstract interface class ToPayReads {
  /// The page of the list [question] names that starts after [after].
  Future<ToPayPage> fetchToPay(String workspaceId, ToPayQuestion question, {ToPayCursor? after});
}

/// The first [pages] pages of a list as one, each asked for where the one before ended. A purchase that moved while they
/// were read is shown once.
Future<ToPayPage> readToPay(ToPayReads reads, String workspaceId, ToPayQuestion question, {int pages = 1}) async {
  final first = await reads.fetchToPay(workspaceId, question);
  final rows = {for (final r in first.rows) r.obligation.id: r};
  var next = first.next;
  for (var page = 1; page < pages && next != null; page++) {
    final more = await reads.fetchToPay(workspaceId, question, after: next);
    for (final r in more.rows) {
      rows.putIfAbsent(r.obligation.id, () => r);
    }
    next = more.next;
  }
  return ToPayPage(rows: rows.values.toList(), next: next, totals: first.totals);
}
