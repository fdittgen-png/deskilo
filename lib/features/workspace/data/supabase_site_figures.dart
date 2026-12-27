// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of the sites side by side, from the server.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/bi_query.dart' show BiPeriod;
import '../domain/site_figures.dart';
import 'kpi_answer.dart';

/// Reads them from the server.
class SupabaseSiteFigures implements SiteFiguresRepository {
  const SupabaseSiteFigures(this._client);

  final SupabaseClient _client;

  @override
  Future<SiteFigures> read(String workspaceId, BiPeriod period) async {
    final months = monthsOf(period);
    // consumer-contract: site_figures_v1
    return siteFiguresFromJson(
      await kpiAnswer(_client, 'site_figures_v1', {'p_workspace_id': workspaceId, 'p_from': months.from, 'p_to': months.to}),
    );
  }
}

/// Reads the answer of `site_figures_v1`. A figure this app does not know yet is left out.
@visibleForTesting
SiteFigures siteFiguresFromJson(Object? json) {
  final answer = JsonReader.of(json, context: 'site_figures_v1');
  final figures = JsonReader.of(answer.raw('figures'), context: 'site_figures_v1.figures');
  return SiteFigures(
    fromMonth: answer.string('from'),
    toMonth: answer.string('to'),
    takenOverOn: answer.dateTimeOrNull('taken_over_on'),
    notOver: answer.isTrue('not_over'),
    sites: [
      for (final site in _rows(answer, 'sites')) (id: site.string('id'), name: site.string('name'), gone: site.isTrue('gone')),
    ],
    figures: {
      for (final figure in SiteFigure.values)
        if (figures.raw(figure.wire) case final Object read) figure: _figure(JsonReader.of(read, context: 'site_figures_v1.figure')),
    },
  );
}

/// The rows [key] holds.
Iterable<JsonReader> _rows(JsonReader row, String key) =>
    row.list(key).map((r) => JsonReader.of(r, context: 'site_figures_v1.$key'));

/// One figure, a part for each currency.
SiteFigureRead _figure(JsonReader figure) => (
  partly: figure.isTrue('partly'),
  parts: [
    for (final part in _rows(figure, 'parts'))
      (
        currency: part.stringOrNull('currency'),
        total: num.parse(part.string('total')),
        notPlaced: num.parse(part.string('not_placed')),
        sites: {for (final site in _rows(part, 'sites')) site.string('site_id'): num.parse(site.string('amount'))},
      ),
  ],
);
