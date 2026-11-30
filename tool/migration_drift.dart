// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4552 -- compares a project's migration ledger with the files of supabase/migrations (the logic and its normalisation:
// tool/migration_drift/drift.dart). Run it through scripts/migration_drift.sh, which reads the ledger with the
// developer's own Supabase login:
//
//   dart run tool/migration_drift.dart sql                       # the query that reads the ledger
//   dart run tool/migration_drift.dart check <ledger.json> [--dir supabase/migrations]
//
// <ledger.json> is the query's answer as `supabase db query` prints it ({"rows": [...]}) or a plain list of rows.
// Exit 0 when every entry agrees, 1 when one does not, 64 on a usage error.
import 'dart:convert';
import 'dart:io';

import 'migration_drift/drift.dart';

const ledgerQuery =
    'select version, name, statements from supabase_migrations.schema_migrations order by version';

/// The rows of [json]: `{"rows": [...]}` or a list.
List<LedgerEntry> parseLedger(Object? json) {
  final rows = switch (json) {
    {'rows': final List<Object?> r} => r,
    final List<Object?> r => r,
    _ => throw const FormatException(
      'a ledger is a list of rows, or {"rows": [...]}',
    ),
  };
  return [
    for (final row in rows.cast<Map<String, Object?>>())
      LedgerEntry(
        version: '${row['version']}',
        name: '${row['name']}',
        statements: (row['statements'] as List<Object?>?)
            ?.map((s) => '$s')
            .toList(),
      ),
  ];
}

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln(
      'usage: migration_drift.dart sql | check <ledger.json> [--dir supabase/migrations]',
    );
    exit(64);
  }
  if (args.first == 'sql') {
    stdout.writeln(ledgerQuery);
    return;
  }
  if (args.first != 'check' || args.length < 2) {
    stderr.writeln(
      'usage: migration_drift.dart sql | check <ledger.json> [--dir supabase/migrations]',
    );
    exit(64);
  }
  final at = args.indexOf('--dir');
  final dir = at >= 0 && at + 1 < args.length
      ? args[at + 1]
      : 'supabase/migrations';
  final ledger = parseLedger(jsonDecode(File(args[1]).readAsStringSync()));
  final findings = compareLedger(ledger, (name) {
    final f = File('$dir/$name.sql');
    return f.existsSync() ? f.readAsStringSync() : null;
  });
  stdout.writeln(report(findings));
  exit(findings.every((f) => f.kind == DriftKind.agrees) ? 0 : 1);
}
