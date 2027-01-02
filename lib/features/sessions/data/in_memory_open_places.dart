// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The open class places in memory, for the Demo and the tests: the places the rosters themselves show as open, so the sum
// and the rosters cannot disagree.
import '../domain/open_places.dart';
import 'in_memory_session_roster.dart';

/// The [OpenPlacesPort] over the rosters of [_roster].
class InMemoryOpenPlaces implements OpenPlacesPort {
  const InMemoryOpenPlaces(this._roster);

  final InMemorySessionRoster _roster;

  @override
  Future<List<OpenPlaces>> open(String workspaceId) async {
    final byCurrency = <String, OpenPlaces>{};
    // each session of a course shows the whole course as open: it is counted once, at its first session
    final earliestFirst = [
      for (final session in _roster.sessions)
        for (final place in session.openPlaces)
          if (place.payment!.course == null) (session: session, payment: place.payment!),
      // an appointment cancelled late has no place any more; a course given up is told by the courses
      for (final session in _roster.sessions)
        for (final owed in session.courseOwed)
          if (owed.lateAppointment && owed.payment.openMinor != null) (session: session, payment: owed.payment),
      ...?_roster.courses?.open,
    ]..sort((a, b) => a.session.startsAt.compareTo(b.session.startsAt));
    for (final (:session, :payment) in earliestFirst) {
      // the first class met in a currency is its oldest
      final sum = byCurrency[payment.currency];
      byCurrency[payment.currency] = OpenPlaces(
        currency: payment.currency,
        places: (sum?.places ?? 0) + 1,
        openMinor: (sum?.openMinor ?? 0) + payment.openMinor!,
        oldestSessionId: sum?.oldestSessionId ?? session.sessionId,
        oldestStartsAt: sum?.oldestStartsAt ?? session.startsAt,
      );
    }
    return [...byCurrency.values]
      ..sort((a, b) => a.currency.compareTo(b.currency));
  }
}
