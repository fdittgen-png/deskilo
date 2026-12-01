// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Predicts the contract.txt lines a migration determines on its own, so a
// migration PR carries the right digest on its FIRST push instead of
// waiting for `quality · database` to fail and copying its artifact.
//
//   dart run tool/contract_predict.dart sql supabase/migrations/NNNN_x.sql
//     → prints the query to run on the reference (dev) project AFTER
//       applying the migration there, and what it cannot predict.
//   dart run tool/contract_predict.dart apply supabase/migrations/NNNN_x.sql result.json
//     → splices the query's result into assets/instance/contract.txt.
//
// Only what the file defines WHOLE is predicted: a function it creates or
// drops, the constraints and triggers of a table it creates. Their lines
// on dev equal the replay's (verified for 0330 and 0332). An anchored
// patch is refused: dev's long-patched bodies drift from the replay, so
// that routine's digest still comes from the CI artifact (exit 2).
//
// #4563 -- the lane's whole set, read in one rolled-back step with the function
// snapshots (tool/migration_predict.sh runs these two):
//   dart run tool/contract_predict.dart query <migration>...
//     → the contract select of everything the migrations change: what they
//       define whole, what they patch by anchor or alter, and every
//       constraint and trigger of a table they create or change
//   dart run tool/contract_predict.dart splice <result.json> <migration>...
//     → splices that answer into assets/instance/contract.txt
// A patched or altered routine's line is dev's after the migrations: the
// database job's comparison with the replay stays the proof.
import 'dart:convert';
import 'dart:io';

import 'contract_predict/predict.dart';

const _contract = 'assets/instance/contract.txt';
const _script = 'scripts/contract_check.sh';

// Dart ignores what `main` returns; the exit code is set here.
void main(List<String> args) => exitCode = run(args);

int run(List<String> args) {
  if (args.length == 1 && args[0] == 'full') return _full();
  if (args.isNotEmpty && args[0] == 'query' && args.length >= 2) {
    return _query(args.sublist(1));
  }
  if (args.isNotEmpty && args[0] == 'splice' && args.length >= 3) {
    return _splice(args[1], args.sublist(2));
  }
  if (args.length < 2 || !{'sql', 'apply'}.contains(args[0])) {
    stderr.writeln(
      'usage: contract_predict.dart sql <migration> | '
      'apply <migration> <result.json> | query <migration>... | '
      'splice <result.json> <migration>...',
    );
    return 64;
  }
  final scope = scan(File(args[1]).readAsStringSync());
  for (final u in scope.unsafe) {
    stderr.writeln('NOT PREDICTED: $u — its digest comes from the CI artifact');
  }
  if (args[0] == 'sql') {
    final printed = Process.runSync('bash', [_script, '--print-sql']);
    if (printed.exitCode != 0) {
      stderr.writeln('$_script --print-sql failed: ${printed.stderr}');
      return 1;
    }
    final sql = predictionSql(printed.stdout as String, scope);
    stdout.writeln(
      sql.isEmpty ? '-- nothing this migration defines whole' : sql,
    );
  } else {
    if (args.length < 3) {
      stderr.writeln('apply needs the query result file');
      return 64;
    }
    final entries = parseEntries(File(args[2]).readAsStringSync());
    final file = File(_contract);
    file.writeAsStringSync(splice(file.readAsStringSync(), scope, entries));
    stdout.writeln(
      'spliced ${entries.length} entries for '
      '${scope.routines.length} routines, ${scope.tables.length} tables',
    );
  }
  return scope.unsafe.isEmpty ? 0 : 2;
}

MigrationScope _completeScope(List<String> migrations) => union([
  for (final m in migrations) scan(File(m).readAsStringSync(), complete: true),
]);

int _report(MigrationScope scope) {
  for (final u in scope.unsafe) {
    stderr.writeln('NOT PREDICTED: $u — its digest comes from the CI artifact');
  }
  return scope.unsafe.isEmpty ? 0 : 2;
}

int _query(List<String> migrations) {
  final scope = _completeScope(migrations);
  final printed = Process.runSync('bash', [_script, '--print-sql']);
  if (printed.exitCode != 0) {
    stderr.writeln('$_script --print-sql failed: ${printed.stderr}');
    return 1;
  }
  stdout.writeln(predictionSql(printed.stdout as String, scope));
  return _report(scope);
}

int _full() {
  final printed = Process.runSync('bash', [_script, '--print-sql']);
  if (printed.exitCode != 0) {
    stderr.writeln('$_script --print-sql failed: ${printed.stderr}');
    return 1;
  }
  stdout.writeln(fullContractSql(printed.stdout as String));
  return 0;
}

/// [result]: the scoped lines (a json array), or -- read in the migrations'
/// own transaction -- `{"scoped": [...], "added": [...], "removed": [...]}`.
/// With the before/after difference every changed key is owned, so nothing
/// is left unpredicted.
int _splice(String result, List<String> migrations) {
  final scope = _completeScope(migrations);
  final decoded = jsonDecode(File(result).readAsStringSync());
  final file = File(_contract);
  if (decoded is Map) {
    List<String> list(String k) => [
      for (final e in (decoded[k] as List?) ?? const []) e as String,
    ];
    final changed = changedEntries(list('added'), list('removed'));
    final entries = [...list('scoped'), ...changed.added];
    file.writeAsStringSync(
      splice(file.readAsStringSync(), scope, entries, keys: changed.keys),
    );
    stdout.writeln(
      'spliced ${entries.toSet().length} entries for '
      '${scope.routines.length} routines, ${scope.tables.length} tables and '
      '${changed.keys.length} changed keys',
    );
    return 0;
  }
  final entries = parseEntries(jsonEncode(decoded));
  file.writeAsStringSync(splice(file.readAsStringSync(), scope, entries));
  stdout.writeln(
    'spliced ${entries.length} entries for '
    '${scope.routines.length} routines, ${scope.tables.length} tables',
  );
  return _report(scope);
}
