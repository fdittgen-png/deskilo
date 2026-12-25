// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What became of a statement since a person read it: the lines that came, left or say something else.
import 'package:meta/meta.dart';

import 'session_fee_statements.dart';

/// The differences between a statement as it was read and as it is now.
@immutable
class FeeStatementChanges {
  const FeeStatementChanges({
    required this.beforeMinor,
    required this.afterMinor,
    this.added = const [],
    this.gone = const [],
    this.changed = const [],
  });

  /// Compares [before], as the person read it, with [after].
  factory FeeStatementChanges.between(
    SessionFeeStatement before,
    SessionFeeStatement after,
  ) {
    final was = {for (final l in before.lines) l.id: l};
    final now = {for (final l in after.lines) l.id: l};
    return FeeStatementChanges(
      beforeMinor: before.totalMinor,
      afterMinor: after.totalMinor,
      added: [
        for (final l in after.lines)
          if (!was.containsKey(l.id)) l,
      ],
      gone: [
        for (final l in before.lines)
          if (!now.containsKey(l.id)) l,
      ],
      changed: [
        for (final l in after.lines)
          if (was[l.id] case final old? when !_same(old, l)) l,
      ],
    );
  }

  final int beforeMinor;
  final int afterMinor;
  final List<SessionFeeLine> added;
  final List<SessionFeeLine> gone;

  /// The lines that say something else now, as they are now.
  final List<SessionFeeLine> changed;

  static bool _same(SessionFeeLine a, SessionFeeLine b) =>
      a.feeMinor == b.feeMinor &&
      a.rateMinor == b.rateMinor &&
      a.basis == b.basis &&
      // the fee may stay the same while what it was reckoned from changed
      a.sharePoints == b.sharePoints &&
      a.worthMinor == b.worthMinor &&
      a.worthMissing.length == b.worthMissing.length &&
      a.worthMissing.toSet().containsAll(b.worthMissing) &&
      a.minutes == b.minutes &&
      a.startsAt == b.startsAt &&
      a.serviceId == b.serviceId &&
      a.calledOff == b.calledOff &&
      a.booked == b.booked &&
      a.attended == b.attended &&
      a.noShows == b.noShows &&
      a.lateCancelled == b.lateCancelled;
}
