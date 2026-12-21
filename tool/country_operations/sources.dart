// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5116 -- the sources of the country coverage table, read from the repository: the tax reference bundle, the
// capability evidence's projection and the server's counter registry as the migrations write it. Every reader fails
// loudly on a shape it does not know: a table built from a guess would claim coverage nobody checked.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/country/country_seed.g.dart';
import 'package:deskilo/features/money/application/jurisdiction/installed_coverage.dart';
import 'package:deskilo/features/money/domain/counter_till.dart' show CounterOperation;
import 'package:deskilo/features/workspace/domain/holiday_import.dart' show holidaySourceListsRegions;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../capability_evidence/evidence.dart';
import '../capability_evidence/render.dart' show project;

const coverageDocPath = 'docs/domain/COUNTRY_COVERAGE.md';
const _begin = '<!-- BEGIN GENERATED COVERAGE (dart run tool/build_country_coverage.dart) -->';
const _end = '<!-- END GENERATED COVERAGE -->';

/// The current versions of the bundled reference (those no successor closed): the table states today's rules
/// without naming a day, so two runs on the same tree agree.
TaxReferenceSet currentReference(String root) {
  final set = TaxReferenceSet.parse(
    jsonDecode(File('$root/assets/instance/tax_reference.json').readAsStringSync()),
    origin: TaxReferenceOrigin.bundle,
  );
  return TaxReferenceSet([for (final r in set.rows) if (r.validTo == null) r], origin: set.origin);
}

/// The standing of each operation's capability. A capability-wide record names no country, so it never makes a
/// country qualified: at most it marks the operation stale everywhere.
Map<CoverageOperation, EvidenceStanding> evidenceStandings(String root) {
  final manifest = (jsonDecode(File('$root/$manifestPath').readAsStringSync()) as Map).cast<String, Object?>();
  final caps = {
    for (final c in (project(manifest, Context.load(root))['capabilities'] as List).cast<Map<String, Object?>>())
      c['id']: (c['scopes']! as Map).cast<String, String>(),
  };
  return {
    for (final MapEntry(key: op, value: id) in coverageCapabilities.entries)
      op: switch (caps[id]) {
        null => throw StateError('$manifestPath names no capability `$id`'),
        final s when s.entries.any((e) => isRecorded(e.key) && e.value == 'stale') => EvidenceStanding.stale,
        _ => EvidenceStanding.gated,
      },
  };
}

/// The best record per country and operation among the dated records that name a country. A passing production
/// record whose component has not moved is [EvidenceStanding.production]; a production record whose component moved
/// on is stale; a sandbox record, or one that did not pass, stays gated: it never lifts a country above test only.
Map<String, Map<CoverageOperation, CountryRecord>> countryRecords(String root) {
  final manifest = (jsonDecode(File('$root/$manifestPath').readAsStringSync()) as Map).cast<String, Object?>();
  return countryRecordsOf(project(manifest, Context.load(root)));
}

/// [countryRecords] over a projection already made, so a test can hand it records the manifest does not hold.
Map<String, Map<CoverageOperation, CountryRecord>> countryRecordsOf(Map<String, Object?> projection) {
  final out = <String, Map<CoverageOperation, CountryRecord>>{};
  int rank(EvidenceStanding s) => const [EvidenceStanding.gated, EvidenceStanding.stale, EvidenceStanding.production].indexOf(s);
  for (final c in (projection['capabilities'] as List).cast<Map<String, Object?>>()) {
    for (final e in (c['evidence'] as List).cast<Map<String, Object?>>()) {
      if (e['country'] case final String country) {
        final production = e['environment'] == 'production';
        final standing = switch (e['standing']) {
          'recorded' when production => EvidenceStanding.production,
          'stale' when production => EvidenceStanding.stale,
          _ => EvidenceStanding.gated,
        };
        final op = CoverageOperation.values.byName(e['operation']! as String);
        final byOp = out.putIfAbsent(country, () => {});
        if (byOp[op] case final old? when rank(old.standing) >= rank(standing)) continue;
        byOp[op] = (standing: standing, release: e['release']! as String, channel: e['channel']! as String);
      }
    }
  }
  return out;
}

/// The countries the server's `public_holidays(country, year)` has rules for, read from the last migration that
/// defines it: each rule is one `upper(p_country) = 'XX'` branch.
Set<String> serverHolidayCountries(String root) {
  final definer = RegExp(r'create or replace function public\.public_holidays\(');
  final files = Directory('$root/supabase/migrations').listSync().whereType<File>().where((f) => f.path.endsWith('.sql'))
      .where((f) => definer.hasMatch(f.readAsStringSync())).toList()..sort((a, b) => a.path.compareTo(b.path));
  if (files.isEmpty) throw StateError('no migration defines public.public_holidays');
  return {
    for (final m in RegExp(r"upper\(p_country\) = '([A-Z]{2})'").allMatches(files.last.readAsStringSync())) m.group(1)!,
  };
}

/// The open-data holiday source's measured coverage of [country] as a cell names it; null where it was not measured.
String? holidaySourceOf(String country) => switch (holidaySourceListsRegions(country)) {
  null => null,
  true => 'regional',
  false => 'national only',
};

final _statement = RegExp(r'(insert into|update) public\.counter_country_operations\b(.*?);\s*$', dotAll: true, multiLine: true);
final _literal = RegExp(r"'((?:[^']|'')*)'|(\bnull\b|\btrue\b|\bfalse\b)");

/// The registry `counter_country_operations` as the migrations leave it: `country -> regime -> rows`. Reads the
/// `values` inserts and the literal `update`s; an `insert ... select` copies rows to an operation the till does not
/// sell with (`settle_invoice`), and is refused if it ever names a selling one.
Map<String, Map<String, List<CounterRegistryRow>>> counterRegistry(String root) {
  final rows = <(String, String, String), ({bool supported, bool confirmed})>{};
  final files = Directory('$root/supabase/migrations').listSync().whereType<File>().where((f) => f.path.endsWith('.sql'))
      .toList()..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    for (final m in _statement.allMatches(f.readAsStringSync())) {
      final body = m.group(2)!;
      if (m.group(1) == 'insert into') {
        final values = body.indexOf(RegExp(r'\bvalues\b'));
        if (values < 0) {
          if (RegExp(r"^select o\.country_code, 'settle_invoice'", multiLine: true).hasMatch(body)) continue;
          throw StateError('${f.path}: an insert into counter_country_operations this reader does not know');
        }
        for (final tuple in RegExp(r'^\s*\((.*)\),?\s*$', multiLine: true).allMatches(body.substring(values))) {
          final v = [for (final l in _literal.allMatches(tuple.group(1)!)) l.group(1)?.replaceAll("''", "'") ?? l.group(2)!];
          // country, operation, regime, specification, version, effective_from, adapter, evidence, outcome, reason, confirmed
          if (v.length != 11) throw StateError('${f.path}: a registry row of ${v.length} values');
          rows[(v[0], v[2], v[1])] = (supported: v[8] == 'supported', confirmed: v[10] == 'true');
        }
        continue;
      }
      final where = body.substring(body.indexOf(RegExp(r'\bwhere\b')));
      final outcome = RegExp(r"\boutcome = '(\w+)'").firstMatch(body)?.group(1);
      final country = RegExp(r"\bcountry_code = '([A-Z]{2})'").firstMatch(where)?.group(1);
      final regime = RegExp(r"\bregime = '(\w+)'").firstMatch(where)?.group(1);
      final ops = [
        for (final o in RegExp(r"'(\w+)'").allMatches(
          RegExp(r"\boperation (?:= '\w+'|in \([^)]*\))").firstMatch(where)?.group(0) ?? '',
        ))
          o.group(1)!,
      ];
      final selling = ops.any((o) => CounterOperation.selling.contains(CounterOperation.fromWire(o)));
      if (outcome == null || country == null || regime == null || ops.isEmpty) {
        if (!selling) continue; // a copy between rows of an operation the till does not sell with
        throw StateError('${f.path}: an update of counter_country_operations this reader does not know');
      }
      final confirmed = RegExp(r'\bconfirmed = (true|false)').firstMatch(body)?.group(1);
      for (final op in ops) {
        final old = rows[(country, regime, op)];
        rows[(country, regime, op)] = (
          supported: outcome == 'supported',
          confirmed: confirmed == null ? (old?.confirmed ?? false) : confirmed == 'true',
        );
      }
    }
  }
  final out = <String, Map<String, List<CounterRegistryRow>>>{};
  rows.forEach((k, v) {
    out.putIfAbsent(k.$1, () => {}).putIfAbsent(k.$2, () => []).add((operation: k.$3, supported: v.supported, confirmed: v.confirmed));
  });
  return out;
}

/// Every catalogue country's coverage, in catalogue order.
List<CountryCoverage> catalogueCoverage(String root) {
  final reference = currentReference(root);
  final evidence = evidenceStandings(root);
  final records = countryRecords(root);
  final counter = counterRegistry(root);
  final holidays = serverHolidayCountries(root);
  return [
    for (final c in bundledCountries)
      installedCountryCoverage(
        c.code,
        reference,
        evidence: CoverageEvidence(
          standings: evidence,
          records: records[c.code] ?? const {},
          counter: counter[c.code] ?? const {},
          serverHolidays: holidays.contains(c.code),
          holidaySource: holidaySourceOf(c.code),
        ),
      ),
  ];
}

String _status(CoverageStatus s) => switch (s) {
  CoverageStatus.notApplicable => 'not applicable',
  CoverageStatus.unknown => 'unknown',
  CoverageStatus.unavailable => 'unavailable',
  CoverageStatus.needsSetup => 'needs setup',
  CoverageStatus.testOnly => 'test only',
  CoverageStatus.qualified => 'qualified',
  CoverageStatus.stale => 'stale',
  CoverageStatus.catalogueOnly => 'catalogue only',
};

String _reference(ReferenceConfirmation r) => switch (r) {
  ReferenceConfirmation.noRows => 'no rows',
  ReferenceConfirmation.none => 'none',
  ReferenceConfirmation.partly => 'partly',
  ReferenceConfirmation.all => 'all',
};

/// The column heading of [op].
String _heading(CoverageOperation op) => switch (op) {
  CoverageOperation.vatFiling => 'VAT filing',
  CoverageOperation.einvoiceGeneration => 'e-invoice generation',
  CoverageOperation.einvoiceTransmission => 'e-invoice transmission',
  CoverageOperation.counterSale => 'counter, no register obligation',
  CoverageOperation.fiscalCounterSale => 'counter, register required',
  CoverageOperation.banking => 'banking',
  CoverageOperation.documentFormat => 'document format',
  CoverageOperation.accountingExport => 'accounting export',
  CoverageOperation.archive => 'archive',
  CoverageOperation.holidays => 'public holidays',
  CoverageOperation.payments => 'payment means',
};

/// The table: one row per catalogue country, one column per operation, and the reference column.
String coverageTable(List<CountryCoverage> rows) {
  String cell(CoverageCell c) => c.detail.isEmpty ? _status(c.status) : '${_status(c.status)} (`${c.detail}`)';
  final counts = {for (final s in CoverageStatus.values) s: 0};
  for (final r in rows) {
    for (final c in r.cells.values) {
      counts[c.status] = counts[c.status]! + 1;
    }
  }
  return [
    '| country | ${[for (final op in CoverageOperation.values) _heading(op)].join(' | ')} | reference confirmed |',
    '|---|${'---|' * CoverageOperation.values.length}---|',
    for (final r in rows)
      '| ${r.country} | ${[for (final op in CoverageOperation.values) cell(r[op])].join(' | ')} | ${_reference(r.reference)} |',
    '',
    '${rows.length} countries, ${rows.where((r) => r[CoverageOperation.vatFiling].status != CoverageStatus.catalogueOnly).length} '
        'with an installed module. Cells: '
        '${[for (final e in counts.entries) if (e.value > 0) '${e.value} ${_status(e.key)}'].join(', ')}.',
  ].join('\n');
}

/// [document] with its generated block replaced by [table].
String withCoverageTable(String document, String table) {
  final begin = document.indexOf(_begin);
  final end = document.indexOf(_end);
  if (begin < 0 || end < begin) throw StateError('the generated markers are missing');
  return '${document.substring(0, begin + _begin.length)}\n$table\n${document.substring(end)}';
}
