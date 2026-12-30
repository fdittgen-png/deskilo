// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2600 C2 — the sharded quality run is fail-closed by construction: the
// required context aggregates every shard whatever happened to it, each
// shard runs the selection the tool derives (never a list in the
// workflow), and every shard leaves the artifact the aggregate reads.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import '../../tool/ci_classify/closure.dart' show DatabaseJobs;
import '../../tool/quality_rows/scope.dart';
import '../../tool/quality_rows/scope_map.dart' show ciMachinery;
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
  moneyShard: '45',
  reservationsShard: '30',
  money2Shard: '40',
  workspaceShard: '40',
  restShard: '40',
  coreShard: '40',
};

/// The cap of every shard when every file runs alone (the nightly, or a dispatch with bundle=off): on a
/// slow day (25 December 2026) the caps above cut three of them off before their last files, and the other two came
/// close. On 28 December 2026 the night cut off money2 at 60 and workspace at 40, and rest took 57: those two have 90
/// and workspace has 60. On 30 December 2026 the night cut off reservations at 30, with the stock tests new in it, and
/// UX took 24: they have 90 and 60. Every other run keeps [_timeouts].
const _aloneTimeouts = {
  gateShard: '60',
  gate2Shard: '60',
  moneyShard: '90',
  reservationsShard: '90',
  money2Shard: '90',
  workspaceShard: '90',
  restShard: '90',
  coreShard: '60',
};

/// What the workflow says for the cap of [shard]: one number, or one for files that run alone and one for bundles.
String _timeoutOf(String shard) {
  final alone = _aloneTimeouts[shard];
  if (alone == null) return _timeouts[shard]!;
  return "\${{ (github.event_name == 'schedule' || inputs.bundle == 'off') && $alone || ${_timeouts[shard]} }}";
}

/// Every job with a database of its own, each stood down by the verdict of its
/// group ([DatabaseJobs]).
const _databaseJobs = [
  'database',
  'database_races',
  'database_lifecycle',
  'database_archive',
  'database_topology',
];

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
        contains('bash scripts/test_shard_run.sh $shard'),
        reason: 'one runner: bundles, the lone rerun and the verdict',
      );
      expect(
        run,
        isNot(contains('cp coverage/lcov.info')),
        reason: 'the runner writes shard/lcov.info (the union of both runs)',
      );
      expect('${job['timeout-minutes']}', _timeoutOf(shard), reason: shard);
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

  test('the shard runner runs every file with explicit concurrency, writes '
      'the stream the envelope reads, and reruns a red bundled file alone', () {
    final script = File('scripts/test_shard_run.sh').readAsStringSync();
    expect(script, contains('--concurrency "\$jobs"'));
    expect(script, contains('jobs=\${TEST_CONCURRENCY:-\$(nproc'));
    expect(script, contains('--file-reporter "json:\$stream"'));
    expect(script, contains('run_tests shard/files.txt shard/tests.jsonl'));
    expect(script, contains('echo "\$1" > shard/tests-exit.txt'));
    // The condition of bundling: red bundled -> the red files again, alone,
    // in this job; the verdict is that lone run.
    expect(script, contains('rcode=\$(run_tests shard/rerun.txt shard/rerun.jsonl)'));
    expect(script, contains('[ "\$rcode" -ne 0 ] && finish "\$rcode"'));
    expect(script, contains('test_bundles.dart merge'));
    expect(
      File('tool/test_bundles.dart').readAsStringSync(),
      contains('BUNDLE LEAK'),
    );
    // A runner short of memory says what holds it before it is stopped.
    expect(script, contains('[ "\$free" -ge 2048 ] || largest_processes'));
  });

  test('coverage is off only on a dispatched train or check run, bundles '
      'off on the nightly; the aggregate and the report read the same '
      'values', () {
    final wf =
        loadYaml(File('.github/workflows/quality.yml').readAsStringSync())
            as YamlMap;
    final env = wf['env'] as YamlMap;
    expect(
      env['TEST_COVERAGE'],
      "\${{ github.event_name == 'workflow_dispatch' && "
      "(startsWith(github.ref, 'refs/heads/train/') || "
      "startsWith(github.ref, 'refs/heads/check/')) && 'off' || 'on' }}",
      reason: 'a pull request (the batch) and master keep the 65% gate',
    );
    expect(
      env['TEST_BUNDLES'],
      "\${{ (github.event_name == 'schedule' || inputs.bundle == 'off') "
      "&& 'off' || 'on' }}",
    );
    final code = _jobs()['code'] as YamlMap;
    final run = _run(code);
    expect(run, contains('plan --coverage "\$TEST_COVERAGE"'));
    expect(run, contains('Coverage|not_measured|'));
    expect(
      File('scripts/quality_report.sh').readAsStringSync(),
      contains('[ "\${TEST_COVERAGE:-on}" = "off" ]'),
    );
  });

  test('the browser startup proof is executed, checked and gates the job', () {
    // #3475 -- it runs in the static gates job, beside the tests
    final gate = _jobs()['static'] as YamlMap;
    final steps = (gate['steps'] as YamlList).cast<YamlMap>();
    final browser = steps.firstWhere((s) => s['id'] == 'browser_startup');
    expect(browser['continue-on-error'], isTrue);
    final script = '${browser['run']}';
    expect(script, contains('--platform chrome'));
    // A browser that never answers ends on a limit of its own, not on the job's.
    expect(browser['timeout-minutes'], lessThanOrEqualTo(10));
    expect(script, contains('timeout --kill-after='));
    expect(script, contains('test/browser/deployment_base_web_test.dart'));
    // the till's offline sales on the browser's own storage
    expect(script, contains('test/browser/till_offline_store_web_test.dart'));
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
      'secrets',
      'static',
      'packages',
      'scope',
      ..._databaseJobs,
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
    // the secret scan and the static gates are jobs of the run, not test shards
    expect(
      (code['needs'] as YamlList).toSet(),
      {..._shardJobs.values, 'secrets', 'static', 'packages', 'tested', 'scope'},
    );
    final gate = _run(code).split('scripts/job_gate.sh').last;
    for (final id in [..._shardJobs.values, 'secrets', 'static', 'packages']) {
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
      containsAll([..._shardJobs.values, 'secrets', 'static', 'packages']),
    );
    final gate = _run(report);
    for (final id in [..._shardJobs.values, 'secrets', 'static', 'packages']) {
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
            'quality-database-races',
            'quality-database-lifecycle',
            'quality-database-archive',
            'quality-database-topology',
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

    test('the report reads exactly classification, code and the five '
        'database jobs\' rows and gates on each download', () {
      expect(downloads('report'), [
        'quality-classification$_attempt',
        'quality-code$_attempt',
        'quality-database$_attempt',
        'quality-database-races$_attempt',
        'quality-database-lifecycle$_attempt',
        'quality-database-archive$_attempt',
        'quality-database-topology$_attempt',
      ]);
      final gate = _run(_jobs()['report'] as YamlMap);
      for (final id in const [
        'dl_classification',
        'dl_code',
        'dl_database',
        'dl_database_races',
        'dl_database_lifecycle',
        'dl_database_archive',
        'dl_database_topology',
      ]) {
        expect(gate, contains('steps.$id.outcome'));
        expect(gate, contains('steps.earlier.outputs.$id'));
      }
    });

    test('each database job reads this attempt\'s classification', () {
      for (final id in _databaseJobs) {
        expect(downloads(id), ['quality-classification$_attempt'], reason: id);
      }
    });

    test('the report waits for every database job and fails closed on '
        'each', () {
      final report = _jobs()['report'] as YamlMap;
      expect(
        report['needs'] as YamlList,
        containsAll(_databaseJobs),
      );
      final gate = _run(report);
      for (final id in _databaseJobs) {
        expect(gate, contains('needs.$id.result'));
      }
    });

    // The verdict a job asks for, the record it stands down on and the reason
    // its rows carry must be one discipline: a job that read another's would
    // stand down without a verdict on its own work.
    test('each database job stands down on the verdict of its group, and only '
        'with that verdict on record', () {
      for (final id in _databaseJobs) {
        final jobs = DatabaseJobs.values.singleWhere((g) => g.holds(id));
        final other = DatabaseJobs.values.singleWhere((g) => g != jobs);
        final job = _jobs()[id] as YamlMap;
        final env = job['env'] as YamlMap;
        final output = 'needs.scope.outputs.${jobs.discipline}';
        expect(env['DB_VERDICT'], '\${{ $output }}', reason: id);
        expect(
          env['DB_REQUIRED'],
          "\${{ $output != 'not_applicable' }}",
          reason: id,
        );
        final run = _run(job);
        expect(run, contains('^${jobs.discipline}\\|not_applicable'), reason: id);
        expect(run, contains('^${jobs.discipline}|not_applicable'), reason: id);
        expect(run, isNot(contains('^${other.discipline}')), reason: id);
      }
    });

    test('the scope job accepts every id a scope may name', () {
      final ids = RegExp(r"ids='([^']+)'").firstMatch(
        _run(_jobs()['scope'] as YamlMap),
      );
      expect(ids!.group(1)!.split('|'), [...scopeShardIds, ...serverScopeIds]);
    });
  });

  group('the lint preview', () {
    final preview = loadYaml(
      File('.github/workflows/lint-preview.yml').readAsStringSync(),
    ) as YamlMap;
    final inputs = ((preview['on'] as YamlMap)['workflow_dispatch']
        as YamlMap)['inputs'] as YamlMap;
    final jobs = preview['jobs'] as YamlMap;
    YamlMap step(String job, String name) =>
        ((jobs[job] as YamlMap)['steps'] as YamlList)
            .cast<YamlMap>()
            .singleWhere((s) => '${s['name']}'.startsWith(name));

    /// The files the selection step hands to part [part] of [parts], in a
    /// folder that holds nothing but the folders the step names itself.
    List<String> selected({
      String paths = '',
      String picks = '',
      bool crosscut = false,
      int part = 1,
      int parts = 1,
    }) {
      final root = Directory.systemTemp.createTempSync('lint_preview_');
      try {
        final run = '${step('tests', 'The test files')['run']}';
        for (final m in RegExp(r'test/[a-z0-9_/]+').allMatches(run)) {
          File('${root.path}/${m[0]}/one_test.dart').createSync(recursive: true);
        }
        File('${root.path}/test/features/money/a_test.dart')
            .createSync(recursive: true);
        final result = Process.runSync(
          'bash',
          ['-eo', 'pipefail', '-c', run],
          workingDirectory: root.path,
          environment: {
            'PATHS': paths,
            'PICKS': picks,
            'CROSSCUT': '$crosscut',
            'PART': '$part',
            'PARTS': '$parts',
          },
        );
        if (result.exitCode != 0) return ['${result.stdout}'.trim()];
        return File('${root.path}/shard/files.txt').readAsLinesSync();
      } finally {
        root.deleteSync(recursive: true);
      }
    }

    // The merge run repeats every cross-cutting folder; a preview runs them
    // only for an item that merges without one, and never in place of the lint.
    test('runs the cross-cutting folders on request only', () {
      expect((inputs['crosscut'] as YamlMap)['type'], 'boolean');
      expect((inputs['crosscut'] as YamlMap)['default'], isFalse);
      expect(selected(), [
        'test/i18n/one_test.dart',
        'test/lint/one_test.dart',
      ]);
      expect(
        selected(crosscut: true),
        containsAll([
          'test/lint/one_test.dart',
          'test/a11y/one_test.dart',
          'test/ux/one_test.dart',
          'test/core/navigation/one_test.dart',
        ]),
      );
    });

    test('runs the picks beside the lint, and given paths alone', () {
      expect(selected(picks: 'test/features/money'), [
        'test/features/money/a_test.dart',
        'test/i18n/one_test.dart',
        'test/lint/one_test.dart',
      ]);
      expect(
        selected(
          paths: 'test/features/money/a_test.dart',
          picks: 'test/ux',
          crosscut: true,
        ),
        ['test/features/money/a_test.dart'],
      );
      expect((jobs['gates'] as YamlMap)['if'], r"${{ inputs.paths == '' }}");
    });

    test('its parts together run every file once', () {
      final whole = selected(crosscut: true);
      final parts = [
        for (var i = 1; i <= 4; i++)
          ...selected(crosscut: true, part: i, parts: 4),
      ];
      expect(parts..sort(), whole);
    });

    // A list one number short would leave out a sixth of the files, and the
    // run would be green.
    test('every number of parts it offers starts all of them', () {
      final tests = jobs['tests'] as YamlMap;
      final matrix = (tests['strategy'] as YamlMap)['matrix'] as YamlMap;
      final lists = jsonDecode(
        RegExp(r"fromJSON\('([^']+)'\)\[inputs\.parts\]")
            .firstMatch('${matrix['part']}')![1]!,
      ) as Map<String, dynamic>;
      final offered = (inputs['parts'] as YamlMap)['options'] as YamlList;
      expect(lists.keys, offered);
      expect(offered, contains((inputs['parts'] as YamlMap)['default']));
      for (final n in offered) {
        expect(lists[n], [for (var i = 1; i <= int.parse('$n'); i++) i]);
      }
    });

    test('refuses a path outside test/, one that climbs and one that is not '
        'there', () {
      expect(selected(picks: 'lib/main.dart').single, contains('::error::only'));
      expect(selected(picks: 'test/../lib').single, contains('::error::a path'));
      expect(selected(picks: 'test/none').single, contains('::error::no such'));
    });

    // One process per file made a preview hold ten more runners, while the
    // merge runs waited for one.
    test('runs its tests bundled, and names what failed and why', () {
      final tests = step('tests', 'The tests');
      expect(tests['run'], contains('scripts/test_shard_run.sh'));
      expect((tests['env'] as YamlMap)['TEST_COVERAGE'], 'off');
      final verdict = step('tests', 'The verdict');
      expect(verdict['if'], 'always()');
      expect(verdict['run'], contains('scripts/branch_check_summary.py'));
      expect(verdict['run'], contains('--reasons'));
    });

    test('a red gate does not hide the next one', () {
      final steps = ((jobs['gates'] as YamlMap)['steps'] as YamlList)
          .cast<YamlMap>();
      final first = steps.indexWhere((s) => '${s['name']}'.startsWith('l10n'));
      expect(first, isPositive);
      for (final s in steps.skip(first)) {
        expect('${s['if']}', contains('!cancelled()'), reason: '${s['name']}');
      }
    });
  });

  // A dispatcher must never be able to narrow a queue run: the scope is
  // computed inside the workflow, by the calculator of the base, and every
  // job reads that computed value.
  group('the run scope is computed in the workflow, never dispatched', () {
    final source = File('.github/workflows/quality.yml').readAsStringSync();
    final workflow = loadYaml(source) as YamlMap;
    final jobs = workflow['jobs'] as YamlMap;
    final scopeRun = _run(jobs['scope'] as YamlMap);

    test('no dispatch input can name a scope', () {
      final dispatch = (workflow['on'] as YamlMap)['workflow_dispatch'];
      final inputs = dispatch is YamlMap
          ? dispatch['inputs'] as YamlMap?
          : null;
      expect(inputs?.keys ?? const [], isNot(contains('scope')));
      expect(source, isNot(contains('inputs.scope')));
      expect(source, isNot(contains('github.event.inputs')));
    });

    test('QUALITY_SCOPE comes from the scope job only, on every job that '
        'reads it; that job classifies the change with the scope it computed, '
        'and with `full` when the calculator died', () {
      final top = workflow['env'] as YamlMap;
      expect(top.keys, isNot(contains('QUALITY_SCOPE')));
      const computed = "\${{ needs.scope.outputs.scope || 'full' }}";
      var readers = 0;
      for (final MapEntry(key: id, value: job) in jobs.entries) {
        final env = (job as YamlMap)['env'] as YamlMap?;
        final reads =
            _run(job).contains('QUALITY_SCOPE') || id == 'report';
        if (!reads) continue;
        readers++;
        expect(env?['QUALITY_SCOPE'], computed, reason: '$id');
        expect(job['needs'] as YamlList, contains('scope'), reason: '$id');
      }
      // the seven scoped shards, code and report
      expect(readers, 9);
      final steps = ((jobs['scope'] as YamlMap)['steps'] as YamlList)
          .cast<YamlMap>();
      YamlMap step(String id) => steps.singleWhere((s) => s['id'] == id);
      expect(step('compute')['continue-on-error'], isTrue);
      expect(
        (step('verdict')['env'] as YamlMap)['QUALITY_SCOPE'],
        "\${{ steps.compute.outputs.scope || 'full' }}",
      );
      expect(steps.indexOf(step('compute')), lessThan(steps.indexOf(step('verdict'))));
      expect(
        RegExp('QUALITY_SCOPE:').allMatches(source).length,
        readers + 1,
        reason: 'no other definition of QUALITY_SCOPE',
      );
    });

    test('only a dispatch on train/* or check/* is scoped; anything else is '
        'full', () {
      final job = jobs['scope'] as YamlMap;
      expect(
        (job['env'] as YamlMap)['QUEUE_RUN'],
        "\${{ github.event_name == 'workflow_dispatch' && "
        "(startsWith(github.ref, 'refs/heads/train/') || "
        "startsWith(github.ref, 'refs/heads/check/')) }}",
      );
      expect(scopeRun, contains(r'[ "$QUEUE_RUN" = "true" ] || emit full'));
      expect(
        (job['outputs'] as YamlMap)['scope'],
        r'${{ steps.compute.outputs.scope }}',
      );
    });

    test('the base is the merge base with the newest int, and its own '
        'calculator judges the head', () {
      expect(
        scopeRun,
        contains('refs/heads/int/v3-r*:refs/remotes/origin/int/v3-r*'),
      );
      expect(scopeRun, contains('sort -n | tail -n 1'));
      expect(
        scopeRun,
        contains(r'git merge-base HEAD "refs/remotes/origin/int/$int"'),
      );
      expect(scopeRun, contains(r'git worktree add --detach "$base" "$mb"'));
      expect(scopeRun, contains(r'cd "$base" && dart tool/quality_scope.dart'));
      expect(scopeRun, contains(r'--root "$GITHUB_WORKSPACE"'));
    });

    test('a change to the CI machinery is full in the workflow itself, for '
        'every path the map refuses', () {
      final line = RegExp(
        r"grep -qE '([^']+)' <<<"
        r'"\$changed"',
      ).firstMatch(scopeRun);
      expect(line, isNotNull);
      final refused = RegExp(line!.group(1)!);
      for (final m in ciMachinery) {
        final sample = m.endsWith('/') || m.endsWith('_') ? '${m}x.dart' : m;
        expect(refused.hasMatch(sample), isTrue, reason: m);
      }
      expect(refused.hasMatch('lib/features/money/a.dart'), isFalse);
      expect(refused.hasMatch('scripts/other.sh'), isFalse);
    });
  });
}
