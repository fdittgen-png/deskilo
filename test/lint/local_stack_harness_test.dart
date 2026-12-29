// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1446 C5 — one local stack per job, and nothing order-dependent on it.
//
// The database job starts its stack once, as the migration replay, and
// every consumer attaches to that stack: the address comes from the
// composite action's output, never from a second start. Fixtures that
// stay in the shared database run after every step that expects to find
// only its own rows there; drills that need a database of their own
// come last. Every pgTAP file is one transaction that rolls back, and
// every script the job runs either names its rows by run, removes them,
// works in its own database, or writes nothing. A producer added later
// (MCP, auth) is one more step after the stack, and this lint says so
// when it is not.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';
import 'lint_sources.dart';

const _action = './.github/actions/local-stack';
const _actionFile = '.github/actions/local-stack/action.yml';
const _address = r'${{ steps.migrations.outputs.db-url }}';

/// Steps whose fixtures stay in the shared database (the restore seed
/// persists; `restore` is the boundary), in the order the job must keep
/// them. The drills that work in databases of their own run in the
/// lifecycle and the archive job, each on its own stack. The
/// two-session scripts run in the races job, on its own stack.
const _sharedThenSeed = [
  'payments', 'settlement', // own rows, by run
  'restore', // the seed persists: after the two above
];
/// The step of the races job; scripts/races_run.sh holds the list of what it
/// starts, each on a copy of the database.
const _races = ['race'];
const _ownDatabases = ['lifecycle', 'archive'];

YamlMap _yaml(String path) =>
    loadYaml(File(path).readAsStringSync()) as YamlMap;
/// A job that calls a reusable workflow has no steps of its own.
List<YamlMap> _steps(YamlMap job) =>
    ((job['steps'] as YamlList?) ?? YamlList()).cast<YamlMap>();
List<YamlMap> _job(String id) =>
    _steps((_yaml('.github/workflows/quality.yml')['jobs'] as YamlMap)[id] as YamlMap);
List<YamlMap> _database() => _job('database');
/// The second database job: the install, resume and upgrade drills.
List<YamlMap> _lifecycle() => _job('database_lifecycle');
/// The fifth: the populated upgrade, on a stack of its own.
List<YamlMap> _archive() => _job('database_archive');
/// The fourth: the physical topology, on a stack of its own.
List<YamlMap> _topology() => _job('database_topology');
/// The third: the scripts that need two real sessions.
List<YamlMap> _raceJob() => _job('database_races');
const _databaseJobs = [
  'database',
  'database_races',
  'database_lifecycle',
  'database_archive',
  'database_topology',
];
Iterable<File> _files(String dir, String ext) =>
    filesWithExtension(dir, ext, recursive: true);
String _run(YamlMap s) => '${s['run'] ?? ''}';

void main() {
  test('a local stack starts in exactly one place: the composite action', () {
    expect(File(_actionFile).readAsStringSync(), contains('supabase start'));
    for (final w in _files('.github/workflows', '.yml')) {
      for (final job in (_yaml(w.path)['jobs'] as YamlMap).values) {
        for (final s in _steps(job as YamlMap)) {
          expect(_run(s), isNot(contains('supabase start')), reason: w.path);
        }
      }
    }
    for (final s in _files('scripts', '.sh')) {
      final body = s.readAsStringSync();
      expect(body, isNot(contains('supabase start')), reason: s.path);
      expect(body, isNot(contains('supabase db reset')), reason: s.path);
    }
  });

  test('a start runs again for the runner and for an outage of the registry, never for the code', () {
    final start = _steps(_yaml(_actionFile)['runs'] as YamlMap).firstWhere((s) => _run(s).contains('supabase start'));
    final again = RegExp(RegExp(r"grep -qE '([^']+)'").firstMatch(_run(start))![1]!);
    for (final line in const [
      'failed to set up container networking: driver failed',
      'failed to bind host port 0.0.0.0:54322/tcp: address already in use',
      'failed to fetch oauth token: unexpected status from POST request to https://ghcr.io/token: 503 Service Unavailable',
      'unexpected status from HEAD request to https://ghcr.io/v2/supabase/kong/manifests/2.8.1: 502 Bad Gateway',
    ]) {
      expect(again.hasMatch(line), isTrue, reason: line);
    }
    for (final line in const [
      'ERROR: relation "public.desks" does not exist (SQLSTATE 42P01)',
      'unexpected status from HEAD request to https://ghcr.io/v2/supabase/kong/manifests/2.8.1: 403 Forbidden',
      'unexpected status from GET request to https://ghcr.io/token: 429 Too Many Requests',
    ]) {
      expect(again.hasMatch(line), isFalse, reason: line);
    }
  });

  test('a deadlock while the migrations are applied starts once more and names the migration', () {
    final run = _run(_steps(_yaml(_actionFile)['runs'] as YamlMap).firstWhere((s) => _run(s).contains('supabase start')));
    // Without a migration under way the deadlock is not this case and falls through to the failure.
    expect(run, contains(r'''if [ -n "$migration" ] && grep -q 'deadlock detected' "$RUNNER_TEMP/stack-start.log"; then'''));
    expect(run, contains(r'::warning::local stack: deadlock detected at migration $migration'));
    final second = run.indexOf(r'if [ "$deadlocks" -gt 1 ]; then');
    expect(second, isNonNegative);
    final refused = run.substring(second, run.indexOf('fi', second));
    expect(refused, contains(r'::error::local stack: deadlock detected again, at migration $migration'));
    expect(refused, contains('exit 1'), reason: 'a second deadlock is a failure');
  });

  for (final id in _databaseJobs) {
  test('$id: the job starts it once, as the replay, and every consumer '
      'takes the address from that step', () {
    final steps = _job(id);
    // #2561 C2: the topology's own stacks pass a workdir; the job's
    // ordinary stack, which every discipline shares, takes none.
    final starts = steps
        .where((s) => s['uses'] == _action && (s['with'] as YamlMap?)?['workdir'] == null)
        .toList();
    expect(starts, hasLength(1));
    expect(starts.single['id'], 'migrations');
    expect(starts.single['continue-on-error'], isTrue,
        reason: 'the replay is a row, and the gate reads its outcome');
    final after = steps.skip(steps.indexOf(starts.single) + 1);
    for (final s in after) {
      final run = _run(s);
      expect(run, isNot(contains('supabase status -o env | sed')),
          reason: '${s['name']}: the address is an output, not a re-derivation');
      if (run.contains(r'"$DB_URL"')) {
        expect((s['env'] as YamlMap?)?['DB_URL'], _address, reason: '${s['name']}');
      }
      // A discipline row runs only on a replayed stack; the diagnostics
      // step after a failure is the one legitimate other condition.
      if (s['continue-on-error'] == true) {
        expect(s['if'], "steps.migrations.outcome == 'success'",
            reason: '${s['name']}');
      }
    }
  });
  }

  test('#2561 C2 the topology starts exactly two more stacks, each of its own '
      'directory, and its consumer needs all of them', () {
    for (final id in _databaseJobs.where((id) => id != 'database_topology')) {
      expect(
        _job(id).where((s) => (s['with'] as YamlMap?)?['workdir'] != null),
        isEmpty,
        reason: '$id: the topology stacks start in the topology job only',
      );
    }
    final steps = _topology();
    final extra = steps
        .where((s) => s['uses'] == _action && (s['with'] as YamlMap?)?['workdir'] != null)
        .toList();
    expect(extra.map((s) => s['id']), ['topology_p', 'topology_wb']);
    expect(extra.map((s) => (s['with'] as YamlMap)['workdir']).toSet(), hasLength(2));
    for (final s in extra) {
      expect(s['if'], "steps.migrations.outcome == 'success'");
      expect(s['continue-on-error'], isTrue);
    }
    final ids = steps.map((s) => '${s['id']}').toList();
    final consumer = steps.firstWhere((s) => s['id'] == 'topology');
    for (final id in ['topology_prepare', 'topology_p', 'topology_wb']) {
      expect(ids.indexOf(id), lessThan(ids.indexOf('topology')), reason: id);
      expect(_run(consumer), contains('steps.$id.outcome'), reason: id);
    }
    expect(_run(consumer), contains('test/topology/three_stacks_test.dart'));
    expect(_run(consumer), contains("All tests passed!"),
        reason: 'a skipped test file is not evidence');
    // The ordinary disciplines never attach to the extra stacks, and the
    // stacks are stopped whatever happened.
    final stop = steps.firstWhere((s) => '${s['name']}'.startsWith('Topology stacks, stopped'));
    expect(stop['if'], contains('always()'));
    final gate = steps.firstWhere((s) => s['name'] == 'Gate');
    for (final id in ['topology_prepare', 'topology_p', 'topology_wb', 'topology']) {
      expect(_run(gate), contains('steps.$id.outcome'), reason: 'gate: $id');
    }
    expect(File('.github/quality-manifest.psv').readAsStringSync(),
        contains('Physical topology|database-topology|step|conditional|'));
  });

  test('#2561 L2 the fault cases run alone, after the other topology files, '
      'and the stop lifts any fault first', () {
    final consumer = _topology().firstWhere((s) => s['id'] == 'topology');
    final calls = _run(consumer)
        .split('\n')
        .where((l) => l.trimLeft().startsWith('flutter test '))
        .toList();
    expect(calls, hasLength(2), reason: 'one call for the faults alone');
    expect(calls.first, isNot(contains('topology_faults_test.dart')));
    expect(calls.last, contains('test/topology/topology_faults_test.dart'));
    expect(calls.last, isNot(contains('three_stacks_test.dart')));
    // #2472 C2 -- the directory blocks W-B as well: it shares the fault
    // call, one file at a time, and is never beside the files that need
    // every gateway up.
    expect(calls.last, contains('test/topology/personal_directory_test.dart'));
    expect(calls.last, contains('--concurrency=1'));
    expect(calls.first, isNot(contains('personal_directory_test.dart')));
    // #4159 -- the booking adapter over signed HTTP shares the first call, and
    // a skipped file is not evidence: its scenarios are required by name.
    expect(calls.first, contains('test/topology/booking_http_test.dart'));
    expect(_run(consumer), contains("! grep -q 'booking over signed HTTP'"),
        reason: 'the no-descriptor placeholder is refused');
    final testSource =
        File('test/topology/booking_http_test.dart').readAsStringSync();
    final named = RegExp(r"for scenario in ([^;]*); do")
        .firstMatch(_run(consumer))!
        .group(1)!;
    for (final m in RegExp(r"'([^']+)'").allMatches(named)) {
      expect(testSource.replaceAll(RegExp(r"'\s*\n\s*'"), ''), contains(m[1]),
          reason: 'a required scenario names a test that exists: ${m[1]}');
    }
    expect(_run(consumer),
        contains("grep -q 'All tests passed!' report-topology-faults.log"),
        reason: 'a skipped fault file is not evidence');
    final script = File('scripts/topology_stacks.sh').readAsStringSync();
    final cleanup = script.substring(script.indexOf('\ncleanup() {'));
    expect(cleanup.indexOf('docker unpause'),
        allOf(isNonNegative, lessThan(cleanup.indexOf('supabase stop'))),
        reason: 'a paused gateway is lifted before the stacks stop');
  });

  test('#2561 L2 the Physical topology row reads the same in the manifest '
      'and the workflow, with no apostrophe to end its single-quoted printf',
      () {
    final manifest = File('.github/quality-manifest.psv')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('Physical topology|'))
        .split('|')
        .skip(5)
        .join('|');
    final workflow = RegExp(r"printf 'Physical topology\|%s\|([^\n]*?)\\n'")
        .firstMatch(File('.github/workflows/quality.yml').readAsStringSync())!
        .group(1)!;
    expect(workflow, manifest);
    expect(manifest, isNot(contains("'")));
    expect(manifest, contains('SEP-R3, R4 and R11'));
    expect(manifest, contains('SEP-01 to SEP-05'));
    expect(manifest, contains('#2472 C2'));
  });

  test('shared-database fixtures run before the seed that persists, and '
      'the own-database drills on a stack of their own', () {
    final ids = _database().map((s) => '${s['id']}').toList();
    final positions = [for (final id in _sharedThenSeed) ids.indexOf(id)];
    expect(positions, isNot(contains(-1)), reason: '$ids');
    final restore = ids.indexOf('restore');
    for (final id in _sharedThenSeed.takeWhile((id) => id != 'restore')) {
      expect(ids.indexOf(id), lessThan(restore), reason: '$id after restore');
    }
    for (final id in _ownDatabases) {
      expect(ids, isNot(contains(id)), reason: '$id runs in a job of its own');
    }
    for (final id in _races) {
      expect(ids, isNot(contains(id)), reason: '$id runs in the races job');
    }
    final races = _raceJob().map((s) => '${s['id']}').toList();
    expect(races.where(_races.contains), _races);
    final raceGate = _run(_raceJob().firstWhere((s) => s['name'] == 'Gate'));
    for (final id in _races) {
      expect(raceGate, contains('steps.$id.outcome'), reason: 'gate: $id');
    }
    final own = _lifecycle().map((s) => '${s['id']}').toList();
    expect(own.indexOf('lifecycle'), greaterThan(own.indexOf('migrations')));
    expect(own, isNot(contains('archive')));
    final archive = _archive().map((s) => '${s['id']}').toList();
    expect(archive.indexOf('archive'), greaterThan(archive.indexOf('migrations')));
  });

  test('the archive job prepares the empty project before the first upgrade of it', () {
    final lines = _run(_archive().firstWhere((s) => s['id'] == 'archive'))
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .toList();
    expect(lines.first, 'KEEP_EMPTY=1 PREPARE_ONLY=1 bash scripts/instance_lifecycle_check.sh');
    expect(lines.skip(1), [
      'bash scripts/populated_upgrade_check.sh',
      'STAGE_AT=0689 bash scripts/populated_upgrade_check.sh',
      'STOCK_AT=0747 bash scripts/populated_upgrade_check.sh',
    ]);
  });

  test('every pgTAP file is one transaction that rolls back', () {
    for (final f in _files('supabase/tests/database', '.sql')) {
      final statements = f
          .readAsLinesSync()
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty && !l.startsWith('--'))
          .toList();
      expect(statements.first, 'begin;', reason: f.path);
      expect(statements.last, 'rollback;', reason: f.path);
    }
  });

  test('every script the job runs attaches to the running stack and leaves '
      'the shared database as it found it, or says which database is its own',
      () {
    final scripts = {
      for (final s in [for (final id in _databaseJobs) ..._job(id)])
        ...RegExp(r'scripts/[a-z_]+\.sh').allMatches(_run(s)).map((m) => m[0]!),
      // Two of these may meet on one copy, so the rule holds for them too.
      for (final l in File('scripts/races_run.sh').readAsLinesSync())
        if (RegExp(r'^scripts/[a-z_]+\.sh$').hasMatch(l)) l,
    };
    expect(scripts, hasLength(greaterThanOrEqualTo(7)), reason: '$scripts');
    final dml = RegExp(r'^\s*(insert|update|delete|truncate)\s',
        caseSensitive: false, multiLine: true);
    for (final path in scripts) {
      final body = File(path).readAsStringSync();
      final isolated = body.contains(r'RUN="$$"') || // rows named by run
          body.contains('\ncleanup() {') || // rows removed
          body.contains('create database') || // a database of its own
          !dml.hasMatch(body); // writes nothing
      expect(isolated, isTrue,
          reason: '$path writes to the shared database and neither names '
              'its rows by run, removes them, nor works in its own database');
    }
  });
}
