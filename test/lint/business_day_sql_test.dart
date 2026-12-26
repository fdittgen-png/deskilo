// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day of a business is asked of its own calendar, in the database too. The server counts in UTC: a function that asks
// it for "today" sells at yesterday's rate in Paris for the first hour of a day and puts an evening in New York into the
// next month. The app has the same rule in `business_date_source_test.dart`.
//
// Read are the functions as they stand after every migration (supabase/schema/functions), comments left out. A function
// reads `workspace_today(business)`, or `business_day(business, moment)` for another moment, once, and takes month and
// rate from that day.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Where the functions stand, one file per name.
const _folder = 'supabase/schema/functions';

/// A day, a month or a year read off the server's clock: the ways it is written, in any case and any spacing.
final _serverDay = RegExp(
  r'\bcurrent_date\b'
  r'|\b(?:now\s*\(\s*\)|current_timestamp)\s*::\s*date\b'
  r'|\bto_char\s*\(\s*(?:now\s*\(\s*\)|current_timestamp)\s*,'
  r"|\bdate_trunc\s*\(\s*'(?:day|month|year)'\s*,\s*(?:now\s*\(\s*\)|current_timestamp)\s*\)",
  caseSensitive: false,
);

/// Comments of either kind, which may name what is wrong.
final _comment = RegExp(r'--[^\n]*|/\*.*?\*/', dotAll: true);

/// The server days [sql] reads, as they are written.
List<String> serverDays(String sql) => [for (final m in _serverDay.allMatches(sql.replaceAll(_comment, ''))) m.group(0)!];

/// Why a reference table of a country is read on the server's day: it is asked with a country and no business.
const _country = 'a table of a country, asked with no business at hand';

/// The functions that go on reading the server's day: how often, and why. A new one is an argument, not a number: a
/// function that knows its business has no place here.
const _allowed = <String, (int, String)>{
  'eu_country_code': (2, _country),
  'feature_available_in': (2, _country),
  'is_eu_country': (2, _country),
  'issuing_gate_of': (2, _country),
  'retention_rule_of': (2, _country),
  'sales_tax_status': (4, _country),
  'sales_tax_zip_rate': (2, _country),
  'supplier_tax_identifier': (2, _country),
  'tax_reference': (2, _country),
  'tax_threshold_cents': (2, _country),
  'vat_percent_components': (2, _country),
  'vat_tax_point_policy': (2, _country),
  'withdraw_tax_reference': (1, _country),
  'vat_tax_point': (1, 'asked with a month and no business; nothing in the database calls it: workspace_vat_tax_point took its place'),
  'me_calendar_feed_read_v1': (2, 'the calendar of a person over several businesses: a wide window of moments, no day of a sale'),
  'settle_invoices': (1, 'the day inside the signature of a settlement, a mark that nothing computes again'),
};

void main() {
  test('every way of asking the server for its day is seen', () {
    for (final bad in [
      'select x <= current_date;',
      'select x <= CURRENT_DATE - 1;',
      'v_day := now()::date;',
      'v_day := now( ) :: date;',
      'v_day := current_timestamp::date;',
      "v_period := to_char(now(), 'YYYY-MM');",
      "v_period := to_char( current_timestamp, 'YYYY-MM');",
      "v_from := date_trunc('day', now());",
      "v_from := date_trunc('month', now())::date;",
      "v_from := date_trunc('year', current_timestamp);",
      '-- the day\nselect current_date;',
    ]) {
      expect(serverDays(bad), hasLength(1), reason: bad);
    }
  });

  test('the calendar of the business, a moment and a comment are not', () {
    for (final good in [
      'v_day := public.workspace_today(p_workspace_id);',
      'v_day := public.business_day(p_workspace_id, now());',
      "v_period := to_char(public.workspace_today(p_workspace_id), 'YYYY-MM');",
      "v_from := date_trunc('month', public.workspace_today(p_workspace_id));",
      "v_day := (now() at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date;",
      "v_minute := date_trunc('minute', now());",
      "v_day := date_trunc('day', now(), 'UTC');",
      '-- never current_date\nselect 1;',
      '/* now()::date\n is the server */ select 1;',
      'insert into t (at) values (now());',
    ]) {
      expect(serverDays(good), isEmpty, reason: good);
    }
  });

  test('no function asks the server for its day where the calendar of a business is meant', () {
    final files = [
      for (final f in Directory(_folder).listSync().whereType<File>())
        if (f.path.endsWith('.sql')) f,
    ];
    expect(files.length, greaterThan(1000), reason: 'the functions are read from $_folder');
    final found = <String, List<String>>{};
    for (final f in files) {
      final days = serverDays(f.readAsStringSync());
      if (days.isNotEmpty) found[f.uri.pathSegments.last.replaceAll('.sql', '')] = days;
    }
    expect(
      [
        for (final e in found.entries)
          if (e.value.length > (_allowed[e.key]?.$1 ?? 0)) '${e.key}: ${e.value.join(', ')}',
      ]..sort(),
      isEmpty,
      reason: 'the server counts in UTC. Read public.workspace_today(<business>) once into a variable, or '
          'public.business_day(<business>, <moment>) for another moment, and take day, month and rate from it',
    );
    expect(
      [
        for (final e in _allowed.entries)
          if ((found[e.key]?.length ?? 0) < e.value.$1) '${e.key}: now ${found[e.key]?.length ?? 0}',
      ],
      isEmpty,
      reason: 'a win: lower the number of these in _allowed, or take them out',
    );
  });
}
