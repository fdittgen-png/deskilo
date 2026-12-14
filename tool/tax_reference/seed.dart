// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2477/#2478 -- the seed of the tax reference store. Until #2478 it was READ
// from the Dart constants it replaced; those are gone (the rows are the only
// copy), so the seed is now the bundled copy `assets/instance/tax_reference.json`
// itself -- the app's offline data AND the source of every migration's seed
// block. A row is added to the asset (by hand or by the editor's export) and
// `--migration` writes the rows no earlier migration seeded into that
// migration's block; `test/tool/tax_reference_seed_test.dart` fails when a
// block or the asset drifts from what this file writes.
import 'dart:convert';
import 'dart:io';

/// One seed row (the table's `id` and system columns are the server's).
typedef SeedRow = ({
  String domain,
  String country,
  String key,
  String validFrom,
  String? validTo,
  Map<String, Object?> value,
  String source,
  bool confirmed,
});

const bundledSeedPath = 'assets/instance/tax_reference.json';

/// Every seed row, sorted by domain, country, key and validity.
List<SeedRow> buildTaxReferenceSeed({String path = bundledSeedPath}) {
  final raw = jsonDecode(File(path).readAsStringSync()) as List<Object?>;
  final rows = [
    for (final r in raw.cast<Map<String, Object?>>())
      (
        domain: r['domain']! as String,
        country: r['country']! as String,
        key: r['key']! as String,
        validFrom: r['valid_from']! as String,
        validTo: r['valid_to'] as String?,
        value: (r['value']! as Map).cast<String, Object?>(),
        source: r['source']! as String,
        confirmed: r['confirmed']! as bool,
      ),
  ]..sort((a, b) {
      final byDomain = a.domain.compareTo(b.domain);
      if (byDomain != 0) return byDomain;
      final byCountry = a.country.compareTo(b.country);
      if (byCountry != 0) return byCountry;
      final byKey = a.key.compareTo(b.key);
      return byKey != 0 ? byKey : a.validFrom.compareTo(b.validFrom);
    });
  return rows;
}

String _q(String s) => "'${s.replaceAll("'", "''")}'";

/// One row as a line of a seed block. A version that a successor closes
/// (`validTo`) is seeded OPEN, as the first migration to carry it wrote it:
/// the migration of the successor closes it with an explicit statement
/// before its own block, exactly as `set_tax_reference` does (#2539).
String seedLine(SeedRow r) =>
    '(${_q(r.domain)}, ${_q(r.country)}, ${_q(r.key)}, ${_q(r.validFrom)}, '
    '${_q(jsonEncode(r.value))}::jsonb, ${_q(r.source)}, ${r.confirmed})';

/// The `insert` of the migration's seed block, one row per line.
String taxReferenceSeedSql(List<SeedRow> rows) {
  final lines = [for (final r in rows) seedLine(r)];
  return 'insert into public.tax_reference\n'
      '  (domain, country, key, valid_from, value, source, confirmed)\n'
      'values\n${lines.join(',\n')}\n'
      'on conflict (domain, country, key, valid_from) do nothing;';
}

const seedBegin = '-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)';
const seedEnd = '-- END GENERATED SEED';

/// [migration] with its seed block replaced by the current seed.
String withTaxReferenceSeed(String migration, List<SeedRow> rows) {
  final start = migration.indexOf(seedBegin);
  // the end that closes this block: a migration may carry another tool's block too
  final end = start < 0 ? -1 : migration.indexOf(seedEnd, start);
  if (start < 0 || end < start) {
    throw StateError('the migration has no seed block between "$seedBegin" '
        'and "$seedEnd"');
  }
  return '${migration.substring(0, start)}$seedBegin\n'
      '${taxReferenceSeedSql(rows)}\n${migration.substring(end)}';
}

/// The seed block of [migration], as written.
String? seedBlockOf(String migration) {
  final start = migration.indexOf(seedBegin);
  // the end that closes this block: a migration may carry another tool's block too
  final end = start < 0 ? -1 : migration.indexOf(seedEnd, start);
  if (start < 0 || end < start) return null;
  return migration.substring(start + seedBegin.length + 1, end - 1);
}

/// The app's offline copy: one row per line, sorted, so two pull requests
/// that add different rows merge without a conflict.
String taxReferenceBundleJson(List<SeedRow> rows) {
  final lines = [
    for (final r in rows)
      jsonEncode({
        'domain': r.domain,
        'country': r.country,
        'key': r.key,
        'valid_from': r.validFrom,
        'valid_to': r.validTo,
        'value': r.value,
        'source': r.source,
        'confirmed': r.confirmed,
      }),
  ];
  return '[\n${lines.join(',\n')}\n]\n';
}

/// The rows of [rows] that none of [earlier] migrations seeded: what a new
/// migration's block carries.
List<SeedRow> rowsNotSeededBy(List<SeedRow> rows, Iterable<String> earlier) {
  final seeded = {
    for (final migration in earlier)
      ...?seedBlockOf(migration)?.split('\n').map((l) => l.replaceAll(RegExp(r'[,;]$'), '')),
  };
  return [
    for (final r in rows)
      if (!seeded.contains(seedLine(r))) r,
  ];
}

/// #2488 -- the compile-time copy of the `country` rows, for the places a
/// `CountryCatalog` caller needs an answer before the reference store has
/// been read (and the offline last resort). GENERATED from the same rows the
/// migration seeds, in their `position` order; the live catalogue is the
/// store's, installed by the app once it has read it.
String countrySeedDart(List<SeedRow> rows) {
  // #3852 — the papers of each country's documents, from its own rows.
  final papersOf = {
    for (final r in rows)
      if (r.domain == 'document_paper' && r.validTo == null) r.country: r.value,
  };
  final countries = [for (final r in rows) if (r.domain == 'country' && r.validTo == null) r] // #4648: the versions in force
    ..sort((a, b) {
      final byPosition = (a.value['position']! as int).compareTo(b.value['position']! as int);
      return byPosition != 0 ? byPosition : a.country.compareTo(b.country);
    });
  final b = StringBuffer()
    ..writeln('// SPDX-License-Identifier: AGPL-3.0-or-later')
    ..writeln('// GENERATED by `dart run tool/build_tax_reference_seed.dart` -- do not edit.')
    ..writeln('//')
    ..writeln('// The `country` rows of the tax reference seed (#2488), in catalogue order.')
    ..writeln()
    ..writeln("import 'package:deskilo_document_model/paper.dart';")
    ..writeln()
    ..writeln("import 'country_catalog.dart';")
    ..writeln()
    ..writeln('const List<Country> bundledCountries = [');
  for (final r in countries) {
    final scheme = r.value['banking_scheme']! as String;
    final paper = papersOf[r.country]?['paper'] as String?;
    final papers = (papersOf[r.country]?['papers'] as List?)?.cast<String>();
    final wallets = (r.value['wallets'] as List?)?.cast<String>(); // #4648
    String constant(String wire) => 'Paper.${wire[0].toLowerCase()}${wire.substring(1)}';
    b.writeln(
      "  Country('${r.country}', '${r.value['currency']}', '${r.value['time_zone']}'"
      "${scheme == 'sepa' ? '' : ', scheme: BankingScheme.$scheme'}"
      "${paper == null ? '' : ', paper: ${constant(paper)}'}"
      "${papers == null ? '' : ', papers: [${papers.map(constant).join(', ')}]'}"
      "${wallets == null ? '' : ', wallets: [${wallets.map((w) => "'$w'").join(', ')}]'}),",
    );
  }
  b.writeln('];');
  return b.toString();
}

String _dartString(String s) => "'${s.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";

/// #4536 -- the compile-time copy of the `postal_country` and `subdivision` rows in force, for the places an address
/// is written before the reference store has been read (and the offline last resort). GENERATED from the same rows the
/// migration seeds; the live geography is the store's, installed by the app once it has read it.
String postalGeographySeedDart(List<SeedRow> rows) {
  final open = [for (final r in rows) if (r.validTo == null) r];
  final b = StringBuffer()
    ..writeln('// SPDX-License-Identifier: AGPL-3.0-or-later')
    ..writeln('// GENERATED by `dart run tool/build_tax_reference_seed.dart` -- do not edit.')
    ..writeln('//')
    ..writeln('// The `postal_country` and `subdivision` rows of the tax reference seed (#4536).')
    ..writeln('// ignore_for_file: lines_longer_than_80_chars')
    ..writeln()
    ..writeln("import 'postal_geography.dart';")
    ..writeln()
    ..writeln('const List<PostalCountry> bundledPostalCountries = [');
  for (final r in open.where((r) => r.domain == 'postal_country')) {
    final names = (r.value['names']! as Map).cast<String, String>();
    final langs = names.keys.toList()..sort();
    b.writeln("  PostalCountry('${r.country}', {${[for (final l in langs) "'$l': ${_dartString(names[l]!)}"].join(', ')}}),");
  }
  b
    ..writeln('];')
    ..writeln()
    ..writeln('const Map<String, Map<String, String>> bundledSubdivisions = {');
  final byCountry = <String, List<SeedRow>>{};
  for (final r in open.where((r) => r.domain == 'subdivision')) {
    (byCountry[r.country] ??= []).add(r);
  }
  for (final e in byCountry.entries) {
    b.writeln("  '${e.key}': {");
    for (final r in e.value) {
      b.writeln("    '${r.key}': ${_dartString(r.value['name']! as String)},");
    }
    b.writeln('  },');
  }
  b.writeln('};');
  return b.toString();
}
