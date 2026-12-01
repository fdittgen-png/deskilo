// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4162 (leaf 5) -- the database's one decimal separator
// (format_locale_decimal_separator, the latest migration that defines it)
// agrees with intl for every format locale the app ships, and reads every
// frozen pair (document language _ seller country) the way the app reads it
// (defaultFormatLocale): a newly shipped format locale fails here until the
// migration has its row. A legacy label carries no grouping separator.
import 'dart:io';

import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/locale/report_language.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/number_symbols.dart';
import 'package:intl/number_symbols_data.dart';

/// The latest migration that defines the function.
String _definition() {
  final files =
      Directory('supabase/migrations')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.sql'))
          .where(
            (f) => f.readAsStringSync().contains(
              'function public.format_locale_decimal_separator(',
            ),
          )
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  if (files.isEmpty) {
    throw StateError('no migration defines format_locale_decimal_separator');
  }
  return files.last.readAsStringSync();
}

String _between(String sql, String marker) {
  final from = sql.indexOf('-- BEGIN $marker');
  final to = sql.indexOf('-- END $marker');
  if (from < 0 || to <= from) {
    throw StateError('the migration does not mark its $marker');
  }
  return sql.substring(from, to);
}

String _intl(String locale) {
  final NumberSymbols? symbols =
      numberFormatSymbols[locale] ??
      numberFormatSymbols[locale.split('_').first];
  return symbols!.DECIMAL_SEP;
}

void main() {
  final sql = _definition();
  final rows = [
    for (final m in RegExp(
      r"\((\d+), '([a-z]{2}_[A-Z]{2})', '(.)'\)",
    ).allMatches(_between(sql, 'FORMAT LOCALE DECIMAL SEPARATORS')))
      (n: int.parse(m[1]!), locale: m[2]!, sep: m[3]!),
  ];
  final americas = {
    for (final m in RegExp(
      "'([A-Z]{2})'",
    ).allMatches(_between(sql, 'AMERICAS REGIONS')))
      m[1]!,
  };

  // the database's reading of a frozen pair, as the function states it
  String database(String pair) {
    final [lang, region] = pair.split('_');
    final exact = rows.where((r) => r.locale == '${lang}_$region').firstOrNull;
    if (exact != null) return exact.sep;
    if (lang == 'es' && americas.contains(region)) {
      return rows.firstWhere((r) => r.locale == 'es_MX').sep;
    }
    final home =
        (rows.where((r) => r.locale.startsWith('${lang}_')).toList()
              ..sort((a, b) => a.n.compareTo(b.n)))
            .firstOrNull;
    return home?.sep ?? '.';
  }

  test('one row per format locale the app ships, in its order', () {
    expect([for (final r in rows) r.locale], kFormatLocales);
    expect(
      [for (final r in rows) r.n],
      [for (var i = 1; i <= rows.length; i++) i],
    );
  });

  test("every row is intl's decimal separator for its locale", () {
    for (final r in rows) {
      expect(r.sep, _intl(r.locale), reason: r.locale);
    }
  });

  test('every frozen pair reads as the app reads it, for every region', () {
    final regions = [
      for (var a = 65; a <= 90; a++)
        for (var b = 65; b <= 90; b++) String.fromCharCodes([a, b]),
    ];
    final languages = {
      ...documentLanguagesShipped,
      for (final l in kFormatLocales) l.split('_').first,
    };
    for (final lang in languages) {
      for (final region in regions) {
        expect(
          database('${lang}_$region'),
          _intl(defaultFormatLocale(lang, region)),
          reason: '${lang}_$region',
        );
      }
    }
  });

  test('no grouping separator: the function knows decimal separators only', () {
    final from = sql.indexOf(
      'function public.format_locale_decimal_separator(',
    );
    final body = sql.substring(from, sql.indexOf(r'$fn$;', from));
    expect(body.toLowerCase(), isNot(contains('group')));
  });
}
