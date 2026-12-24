// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is still open for me at one business, read anew for each question before an act: the booked places and sessions
// through the ports My reservations and My sessions read, the invoices through the one my finances read.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../money/providers/account_activity_providers.dart';
import '../../reservations/domain/my_reservations.dart';
import '../../reservations/domain/reservation.dart';
import '../../reservations/providers/reservation_providers.dart';
import '../../sessions/providers/my_sessions_providers.dart';
import '../domain/open_at_business.dart';

/// The open things of the business with this id on my personal home. It never fails: a part that cannot be read is
/// "not known" in the answer, so the other part is still said.
final openAtBusinessProvider = FutureProvider.autoDispose
    .family<OpenAtBusiness, String>((ref, workspaceId) async {
      final now = ref.watch(clockProvider).now();
      // All watched before the first await; one that fails while another is awaited must not go unhandled.
      final limitsAnswer = ref.watch(myReservationsLimitsProvider.future)..ignore();
      final sourcesAnswer = ref.watch(myReservationsSourcesProvider.future)..ignore();
      final reservations = ref.watch(myReservationsRepositoryProvider);
      final sessions = ref.watch(mySessionsRepositoryProvider);
      final activity = ref.watch(accountActivityRepositoryProvider);

      final limits = await _known('the limits of the reads', () => limitsAnswer);
      Future<T> bounded<T>(Future<T> read) =>
          limits == null ? read : read.timeout(limits.timeout);

      final from = DateTime(now.year, now.month, now.day);
      final to = limits == null ? null : DateTime(from.year, from.month, from.day + limits.maxDays);

      /// The booked places and sessions; null where no source holds the business or one of the two reads failed.
      Future<CountedThings?> places() async {
        if (to == null) return null;
        final source = (await sourcesAnswer)
            .where((s) => s.hostedHere && s.workspaceIds.contains(workspaceId))
            .firstOrNull;
        if (source == null) return null;
        final query = MyReservationsQuery(from: from, to: to, workspaceId: workspaceId);
        final (seats, classes) = await (
          bounded(reservations.page(source, query)),
          bounded(sessions.page(source, query)),
        ).wait;
        final ahead = [
          for (final r in seats.items)
            if (r.workspaceId == workspaceId &&
                r.endsAt.isAfter(now) &&
                (r.status == ReservationStatus.reserved || r.status == ReservationStatus.checkedIn))
              r.id,
          for (final s in classes.items)
            if (s.workspaceId == workspaceId && s.endsAt.isAfter(now) && s.state.confirmed) s.id,
        ];
        return (count: ahead.length, more: seats.hasMore || classes.hasMore);
      }

      /// The invoices still owed there: mine as a member, and those I read for a customer.
      Future<int> invoices() async {
        final overview = await bounded(activity.overview());
        return {
          for (final i in [...overview.invoices, ...overview.billed])
            if (i.workspaceId == workspaceId && i.state.owed && !i.isCreditNote) i.id,
        }.length;
      }

      final (booked, owed) = await (
        _known('the booked places', places),
        _known('the open invoices', invoices),
      ).wait;
      return OpenAtBusiness(
        places: booked,
        // the window ends before [to]: its last day is the one before
        until: to == null ? null : DateTime(to.year, to.month, to.day - 1),
        invoices: owed,
      );
    });

/// What [read] answers, or null, traced, when it fails: the question then says that [what] is not known.
Future<T?> _known<T>(String what, Future<T?> Function() read) async {
  try {
    return await read();
  } on Object catch (e, st) {
    TraceLogger.instance.warn('me', '$what before an act could not be read', error: e, stackTrace: st);
    return null;
  }
}
