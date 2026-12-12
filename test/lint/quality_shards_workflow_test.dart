// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2600 C2 — the sharded quality run is fail-closed by construction: the
// required context aggregates every shard whatever happened to it, each
// shard runs the selection the tool derives (never a list in the
// workflow), and every shard leaves the artifact the aggregate reads.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import '../../tool/quality_rows/selection.dart';

const _required = 'analyze · l10n gate · test · coverage';
const _attempt = '-attempt-\${{ github.run_attempt }}';
const _shardJobs = {
  gateShard: 'gate',
  gate2Shard: 'gate2',
  moneyShard: 'money',
  reservationsShard: 'reservations',
  money2Shard: 'money2',
  workspaceShard: 'workspace',
  restShard: 'rest',
  coreShard: 'core',
};

/// #3166 — each shard's cap: 30 minutes for all six. The four-way split
/// measured up to 20.6 minutes per job over five green runs (setup
/// included) against the 18-minute bar; the six-way split puts each feature
/// shard at about 11-12 minutes of tests. The 30-minute cap still ends a
/// hung job instead of holding the runner for three quarters of an hour.
/// #4746 (9 Dec 2026) — core, workspace, rest and money2 measured 27-28 minutes in one run (48358988855);
/// their cap is 40, not another split: a job costs 3-4 minutes of setup and a runner, the scarcer resource.
/// A shard past 35 minutes is split instead.
const _timeouts = {
  gateShard: '30',
  gate2Shard: '30',
  moneyShard: '30',
  reservationsShard: '30',
  money2Shard: '40',
  workspaceShard: '40',
  restShard: '40',
  coreShard: '40',
};

YamlMap _jobs() =>
    (loadYaml(File('.github/workflows/quality.yml').readAsStringSync())
            as YamlMap)['jobs']
        as YamlMap;

String _run(YamlMap job) => (job['steps'] as YamlList)
    .map((s) => '${(s as YamlMap)['run'] ?? ''}')
    .join('\n');

void main() {
  test('every shard of the plan is a job that selects, runs and records '
      'exactly that shard', () {
    final jobs = _jobs();
    for (final MapEntry(key: shard, value: id) in _shardJobs.entries) {
      final job = jobs[id] as YamlMap;
      final run = _run(job);
      expect(run, contains('quality_shard.dart select --shard $shard '));
      expect(run, contains('quality_shard.dart envelope --shard $shard '));
      expect(
        run,
        contains('flutter test --coverage --concurrency "\$(nproc)"'),
        reason: 'concurrency is explicit, not the runner default',
      );
      expect(run, contains('--file-reporter json:shard/tests.jsonl'));
      expect('${job['timeout-minutes']}', _timeouts[shard], reason: shard);
      final uploads = [
        for (final s in job['steps'] as YamlList)
          if ('${(s as YamlMap)['uses']}'.startsWith('actions/upload-artifact'))
            s,
      ];
      expect(
        uploads.map((u) => '${(u['with'] as YamlMap)['name']}'),
        contains('testshard-$shard$_attempt'),
      );
      final upload = uploads.firstWhere(
        (u) =>
            '${(u['with'] as YamlMap)['name']}' == 'testshard-$shard$_attempt',
      );
      expect(
        upload['if'],
        'always()',
        reason: 'diagnostics are uploaded, never skipped',
      );
      final tests = (job['steps'] as YamlList).cast<YamlMap>().firstWhere(
        (s) => s['id'] == 'tests',
      );
      expect(
        tests['continue-on-error'],
        isTrue,
        reason:
            'the exit is recorded in the envelope, then the Gate fails the job',
      );
      expect(run, contains('steps.tests.outcome'));
    }
    expect(_shardJobs.length, defaultShards(['test/a_test.dart']).length);
  });

  test('the browser startup proof is executed, checked and gates the job', () {
    // #3475 -- it runs in the static gates job, beside the tests
    final gate = _jobs()['static'] as YamlMap;
    final steps = (gate['steps'] as YamlList).cast<YamlMap>();
    final browser = steps.firstWhere((s) => s['id'] == 'browser_startup');
    expect(browser['continue-on-error'], isTrue);
    final script = '${browser['run']}';
    expect(script, contains('--platform chrome'));
    expect(script, contains('test/browser/deployment_base_web_test.dart'));
    expect(script, contains('quality_browser_evidence.dart shard/browser-startup.jsonl'));
    expect(_run(gate), contains('steps.browser_startup.outcome'));
    final upload = steps.firstWhere((s) => '${s['uses']}'.startsWith('actions/upload-artifact'));
    expect('${(upload['with'] as YamlMap)['path']}', contains('shard/browser-startup.jsonl'));
  });

  test('no workflow step lists test files or directories by hand', () {
    final jobs = _jobs();
    for (final id in _shardJobs.values) {
      expect(
        _run(jobs[id] as YamlMap),
        isNot(contains('test/features')),
        reason: 'the selection is the tool\'s walk of test/, not a list here',
      );
    }
  });

  test('#3753 a cancelled run stops its long jobs; only the two required '
      'aggregates report after a cancellation', () {
    // `always()` survives a cancellation: the shards of a superseded head ran
    // to their end and the new head waited behind them (27 of 31 superseded
    // runs on 11 Nov 2026, 230 minutes). `!cancelled()` still runs a job
    // after a skipped or failed dependency.
    const stops = r"${{ !cancelled() && needs.tested.outputs.skip != 'true' }}";
    const reports = "always() && needs.tested.outputs.skip != 'true'";
    final jobs = _jobs();
    for (final id in [
      ..._shardJobs.values,
      'static',
      'classify',
      'database',
      'database_lifecycle',
    ]) {
      expect((jobs[id] as YamlMap)['if'], stops, reason: id);
    }
    for (final id in const ['code', 'report']) {
      expect((jobs[id] as YamlMap)['if'], reports, reason: id);
    }
    final web = loadYaml(
      File('.github/workflows/web.yml').readAsStringSync(),
    ) as YamlMap;
    expect(
      ((web['jobs'] as YamlMap)['build'] as YamlMap)['if'],
      r'${{ !cancelled() }}',
      reason: 'the browser build of a superseded head stops too',
    );
  });

  test('the required context aggregates every shard, is always evaluated '
      'and gates on each result', () {
    final jobs = _jobs();
    final code = jobs['code'] as YamlMap;
    expect(code['name'], _required);
    // #3670 -- evaluated even after a failed shard, skipped only when the
    // tree was already tested.
    expect(code['if'], "always() && needs.tested.outputs.skip != 'true'");
    // #3475 -- the static gates job is a job of the run, not a test shard
    expect(
      (code['needs'] as YamlList).toSet(),
      {..._shardJobs.values, 'static', 'tested'},
    );
    final gate = _run(code).split('scripts/job_gate.sh').last;
    for (final id in [..._shardJobs.values, 'static']) {
      expect(gate, contains('needs.$id.result'));
    }
    for (final step in const ['plan', 'rows', 'lcov', 'coverage', 'countrycov']) {
      expect(gate, contains('steps.$step.outcome'));
    }
    final steps = (code['steps'] as YamlList).cast<YamlMap>();
    for (final id in const ['plan', 'rows', 'lcov', 'coverage', 'countrycov']) {
      expect(steps.firstWhere((s) => s['id'] == id)['if'], 'always()');
    }
    expect(_run(code), contains('quality_rows.dart'));
    expect(_run(code), contains('--plan report/plan.json --shards shards'));
  });

  test('the report job waits for the shards too, and names their results', () {
    final report = _jobs()['report'] as YamlMap;
    expect(
      report['needs'] as YamlList,
      containsAll([..._shardJobs.values, 'static']),
    );
    final gate = _run(report);
    for (final id in [..._shardJobs.values, 'static']) {
      expect(gate, contains('needs.$id.result'));
    }
  });

  test('shard artifacts never match the report job\'s quality-* pattern', () {
    for (final id in _shardJobs.keys) {
      expect('testshard-$id', isNot(startsWith('quality-')));
    }
  });

  // #2639 - a rerun is a new attempt of the same run: nothing one attempt
  // produced may stand in for another's evidence.
  group('artifacts are scoped to the attempt (#2639)', () {
    List<YamlMap> uses(String action) => [
      for (final job in _jobs().values)
        for (final s in (job as YamlMap)['steps'] as YamlList)
          if ('${(s as YamlMap)['uses']}'.startsWith(action)) s,
    ];

    List<String> downloads(String job) => [
      for (final s in (_jobs()[job] as YamlMap)['steps'] as YamlList)
        if ('${(s as YamlMap)['uses']}'.startsWith('actions/download-artifact'))
          '${(s['with'] as YamlMap)['name']}',
    ];

    test('every upload carries the attempt suffix and none overwrites', () {
      final ups = uses('actions/upload-artifact');
      expect(ups, isNotEmpty);
      for (final u in ups) {
        final w = u['with'] as YamlMap;
        expect('${w['name']}', endsWith(_attempt));
        expect(w.containsKey('overwrite'), isFalse);
      }
      final names = ups.map((u) => '${(u['with'] as YamlMap)['name']}');
      expect(
        names,
        containsAll([
          for (final n in const [
            'testshard-gate',
            'testshard-gate2',
            'testshard-money',
            'testshard-money2',
            'testshard-workspace',
            'testshard-rest',
            'testshard-core',
            'quality-code',
            'quality-database',
            'quality-database-lifecycle',
            'quality-timings',
            'quality-report',
            'test-inventory',
          ])
            '$n$_attempt',
        ]),
      );
    });

    test('every download names one current-attempt artifact, never a '
        'pattern or a merge', () {
      final downs = uses('actions/download-artifact');
      expect(downs, isNotEmpty);
      for (final d in downs) {
        final w = d['with'] as YamlMap;
        expect(w.containsKey('pattern'), isFalse);
        expect(w.containsKey('merge-multiple'), isFalse);
        expect('${w['name']}', endsWith(_attempt));
      }
    });

    test('the aggregate downloads each shard into the directory the reader '
        'expects', () {
      final code = _jobs()['code'] as YamlMap;
      final got = {
        for (final d in (code['steps'] as YamlList).cast<YamlMap>().where(
          (s) => '${s['uses']}'.startsWith('actions/download-artifact'),
        ))
          '${(d['with'] as YamlMap)['name']}':
              '${(d['with'] as YamlMap)['path']}',
      };
      expect(got, {
        for (final id in _shardJobs.keys)
          'testshard-$id$_attempt': 'shards/testshard-$id',
      });
    });

    test('the report reads exactly classification, code and both database '
        'jobs\' rows and gates on each download', () {
      expect(downloads('report'), [
        'quality-classification$_attempt',
        'quality-code$_attempt',
        'quality-database$_attempt',
        'quality-database-lifecycle$_attempt',
      ]);
      final gate = _run(_jobs()['report'] as YamlMap);
      for (final id in const [
        'dl_classification',
        'dl_code',
        'dl_database',
        'dl_database_lifecycle',
      ]) {
        expect(gate, contains('steps.$id.outcome'));
        expect(gate, contains('steps.earlier.outputs.$id'));
      }
    });

    test('each database job reads this attempt\'s classification', () {
      for (final id in const ['database', 'database_lifecycle']) {
        expect(downloads(id), ['quality-classification$_attempt'], reason: id);
      }
    });

    test('the report waits for both database jobs and fails closed on '
        'either', () {
      final report = _jobs()['report'] as YamlMap;
      expect(
        report['needs'] as YamlList,
        containsAll(const ['database', 'database_lifecycle']),
      );
      final gate = _run(report);
      expect(gate, contains('needs.database.result'));
      expect(gate, contains('needs.database_lifecycle.result'));
      // Both stand down on the one database verdict, and only with it.
      for (final id in const ['database', 'database_lifecycle']) {
        final env = (_jobs()[id] as YamlMap)['env'] as YamlMap;
        expect(
          env['DB_REQUIRED'],
          r"${{ needs.classify.outputs.database != 'not_applicable' }}",
          reason: id,
        );
      }
    });
  });
}
