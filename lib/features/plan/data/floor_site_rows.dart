// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../domain/floor_sites.dart';

/// Reads what the server answers about the sites the floors had.
FloorSites floorSitesFromRow(Object? row) {
  final answer = JsonReader.of(row, context: 'level_sites_v1');
  return FloorSites(
    today: answer.dateTime('today'),
    openFrom: answer.dateTimeOrNull('open_from'),
    spans: {
      for (final floor in _rows(answer, 'floors')) floor.string('level_id'): [for (final s in _rows(floor, 'spans')) _span(s)],
    },
  );
}

/// The rows [key] holds.
Iterable<JsonReader> _rows(JsonReader row, String key) =>
    row.list(key).map((r) => JsonReader.of(r, context: 'level_sites_v1.$key'));

/// One site a floor had, with its days.
FloorSiteSpan _span(JsonReader span) => (
  siteId: span.stringOrNull('site_id'),
  name: span.string('name'),
  from: span.dateTimeOrNull('from'),
  to: span.dateTimeOrNull('to'),
  takenOver: span.dateTimeOrNull('taken_over_on'),
);
