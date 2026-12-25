// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The confirmed classes whose worth changed since, for the statement kept in memory that can take the difference over, as the
// server names them.
import '../domain/session_fee_rules.dart';
import '../domain/session_fee_statements.dart';
import '../domain/session_fee_worth.dart';
import 'in_memory_fee_books.dart';
import 'in_memory_fee_lines.dart';

/// The classes [s] can correct because their worth changed: on the first open statement after the one that paid them, or on
/// the one that corrects them already. A correction settles the worth it was made at.
List<FeeWorthChange> feeWorthChanges(FeeBooks books, KeptFeeStatement s, List<KeptFeeStatement> all) => [
  if (!s.confirmed)
    for (final paidBy in all)
      if (paidBy.confirmed && paidBy.supplierId == s.supplierId)
        for (final line in paidBy.lines)
          if (line.kind == FeeLineKind.session && line.basis == FeeBasis.share)
            ?_changeOf(books, s, all, paidBy, line),
];

/// What changed about [line], confirmed on [paidBy]; null when nothing did, or when another statement than [s] says it.
FeeWorthChange? _changeOf(
  FeeBooks books,
  KeptFeeStatement s,
  List<KeptFeeStatement> all,
  KeptFeeStatement paidBy,
  SessionFeeLine line,
) {
  // the latest first: the correction still open, then those confirmed last
  final corrections = [
    for (final x in all)
      for (final l in x.lines)
        if (l.correctsLineId == line.id) (on: x, line: l),
  ]..sort((a, b) => a.on.confirmed == b.on.confirmed
        ? b.on.periodStart.compareTo(a.on.periodStart)
        : a.on.confirmed
        ? 1
        : -1);
  final open = corrections.where((c) => !c.on.confirmed).firstOrNull?.on ?? _firstOpenAfter(paidBy, all);
  if (open?.id != s.id) return null;
  final paid = corrections.fold(line.feeMinor, (sum, c) => sum + c.line.feeMinor);
  final then = [for (final c in corrections) ?c.line.worthMinor].firstOrNull ?? line.worthMinor ?? 0;
  final now = books.worthOf(line.sessionId!).minor;
  final fee = feeShareOf(now, line.sharePoints!);
  if (now == then || fee == paid) return null;
  return FeeWorthChange(
    lineId: line.id,
    practitionerName: line.practitionerName,
    serviceName: line.serviceName,
    day: line.day,
    sharePoints: line.sharePoints!,
    worthThen: then,
    worthNow: now,
    feePaid: paid,
    feeNow: fee,
  );
}

/// The first statement of the supplier after [paidBy] that is still open.
KeptFeeStatement? _firstOpenAfter(KeptFeeStatement paidBy, List<KeptFeeStatement> all) => ([
  for (final x in all)
    if (!x.confirmed && x.supplierId == paidBy.supplierId && x.periodStart.isAfter(paidBy.periodStart)) x,
]..sort((a, b) => a.periodStart.compareTo(b.periodStart))).firstOrNull;
