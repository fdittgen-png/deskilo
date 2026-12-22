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
    final earliestFirst = [..._roster.sessions]
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    for (final session in earliestFirst) {
      for (final payment in session.openPlaces.map((p) => p.payment!)) {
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
    }
    return [...byCurrency.values]
      ..sort((a, b) => a.currency.compareTo(b.currency));
  }
}
