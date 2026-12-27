// SPDX-License-Identifier: AGPL-3.0-or-later

/// One stretch of days a floor spends at one site. [from] is empty for the first one, which holds since always, and [to],
/// its last day, for the one that lasts. [takenOver] is the day from which on it is known: the site before was not kept.
typedef FloorSiteSpan = ({String? siteId, String name, DateTime? from, DateTime? to, DateTime? takenOver});

/// The sites the floors of a business had, and the days a move may count from.
class FloorSites {
  const FloorSites({required this.today, this.openFrom, this.spans = const {}});

  /// Reads the answer of the server.
  factory FloorSites.fromJson(Map<String, dynamic> json) => FloorSites(
    today: DateTime.parse(json['today'] as String),
    openFrom: _day(json['open_from']),
    spans: {
      for (final floor in (json['floors'] as List).cast<Map<String, dynamic>>())
        floor['level_id'] as String: [
          for (final span in (floor['spans'] as List).cast<Map<String, dynamic>>())
            (
              siteId: span['site_id'] as String?,
              name: span['name'] as String,
              from: _day(span['from']),
              to: _day(span['to']),
              takenOver: _day(span['taken_over_on']),
            ),
        ],
    },
  );

  static DateTime? _day(Object? value) => value is String ? DateTime.parse(value) : null;

  /// The day of the business, the latest a move may count from.
  final DateTime today;

  /// The first day after the closed periods of the books, the earliest a move may count from; empty while none is closed.
  final DateTime? openFrom;

  /// The stretches of each floor by its id, the oldest first.
  final Map<String, List<FloorSiteSpan>> spans;

  /// The sites [levelId] had before the present one, the newest first.
  List<FloorSiteSpan> earlier(String levelId) {
    final all = spans[levelId] ?? const <FloorSiteSpan>[];
    return all.isEmpty ? const [] : all.sublist(0, all.length - 1).reversed.toList();
  }
}
