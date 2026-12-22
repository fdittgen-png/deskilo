// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1446 / #1334 — the gate's own red controls.
//
// `scripts/quality_report.sh` is what makes the pipeline a gate: it
// renders the table AND decides the exit code, from the rows the jobs
// wrote and the manifest that says which rows must exist. Everything
// else in the pipeline is checked by something; the checker was not.
//
// A gate that cannot be shown to fail is a decoration, so each refusal
// is driven here through the real script: a discipline that regressed, a
// row whose job died, a row nobody declared, a `skipped` that is not
// allowed to be skipped, a `not_applicable` with no classifier verdict
// behind it, and the case where every artifact was lost.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _manifest = '''
# name|job|kind|conditional|paths|evidence
Tests|code|step|||the whole suite
Coverage|code|step|coverage||by layer and in total
Tenant isolation|database|step|conditional||the tenancy sweep
''';

late Directory _dir;

/// Runs the real script over [rows] (one `name|outcome|detail` per line)
/// and optional `classification.txt` lines.
({int code, String out}) run(
  String rows, {
  String? classification,
  String coverage = 'on',
  String scope = '',
  String manifestText = _manifest,
  String? plan,
}) {
  final reportDir = Directory('${_dir.path}/report')..createSync();
  File('${reportDir.path}/a.psv').writeAsStringSync(rows);
  if (plan != null) {
    File('${reportDir.path}/plan.json').writeAsStringSync(plan);
  }
  final classificationFile = File('${reportDir.path}/classification.txt');
  if (classification != null) {
    classificationFile.writeAsStringSync(classification);
  }
  final manifest = File('${_dir.path}/manifest.psv')
    ..writeAsStringSync(manifestText);
  final r = Process.runSync(
    'bash',
    ['scripts/quality_report.sh', reportDir.path, manifest.path],
    environment: {'TEST_COVERAGE': coverage, 'QUALITY_SCOPE': scope},
  );
  reportDir.deleteSync(recursive: true);
  return (code: r.exitCode, out: '${r.stdout}${r.stderr}');
}

void main() {
  setUp(() => _dir = Directory.systemTemp.createTempSync('quality-report'));
  tearDown(() => _dir.deleteSync(recursive: true));

  test('every expected row, every outcome a success: green, and the table '
      'says so', () {
    final r = run('Tests|success|1 234 tests\n'
        'Coverage|success|62% by layer\n'
        'Tenant isolation|success|41 tables\n');
    expect(r.code, 0, reason: r.out);
    expect(r.out, contains('✅ PASS'));
    expect(r.out, contains('1 234 tests'));
  });

  test('a discipline that regressed is red, and the report names it', () {
    final r = run('Tests|failure|3 tests failed\n'
        'Coverage|success|62%\n'
        'Tenant isolation|success|41 tables\n');
    expect(r.code, 1);
    expect(r.out, contains("'Tests' regressed"));
    expect(r.out, contains('❌ FAIL'));
  });

  test('a row whose job died is red — a missing row is not a pass', () {
    final r = run('Tests|success|1 234 tests\n'
        'Tenant isolation|success|41 tables\n');
    expect(r.code, 1);
    expect(r.out, contains("no row for 'Coverage'"));
  });

  test('a row nobody declared is red: a renamed step cannot slip out of '
      'the gate by arriving under a new name', () {
    final r = run('Tests|success|1 234 tests\n'
        'Coverage|success|62%\n'
        'Tenant isolation|success|41 tables\n'
        'Vibes|success|felt good\n');
    expect(r.code, 1);
    expect(r.out, contains("row 'Vibes' is not in"));
  });

  test('the same row twice is red — two artifacts, one truth', () {
    final r = run('Tests|success|1 234 tests\n'
        'Tests|success|1 234 tests\n'
        'Coverage|success|62%\n'
        'Tenant isolation|success|41 tables\n');
    expect(r.code, 1);
    expect(r.out, contains("2 rows for 'Tests'"));
  });

  test('skipped passes only where the manifest says a row waits on an '
      'earlier one', () {
    final conditional = run('Tests|success|1 234 tests\n'
        'Coverage|success|62%\n'
        'Tenant isolation|skipped|\n');
    expect(conditional.code, 0, reason: conditional.out);
    expect(conditional.out, contains('⏭️ SKIPPED'));

    final unconditional = run('Tests|success|1 234 tests\n'
        'Coverage|skipped|\n'
        'Tenant isolation|success|41 tables\n');
    expect(unconditional.code, 1);
    expect(unconditional.out, contains("'Coverage' did not run"));
  });

  test('not_applicable needs the classifier verdict on record', () {
    const rows = 'Tests|success|1 234 tests\n'
        'Coverage|success|62%\n'
        'Tenant isolation|not_applicable|\n';

    final claimed = run(rows);
    expect(claimed.code, 1, reason: 'no classification.txt behind the claim');
    expect(claimed.out, contains('without the classifier'));

    final onRecord = run(rows, classification: 'database|not_applicable|no '
        'database path changed|v1\n');
    expect(onRecord.code, 0, reason: onRecord.out);
    expect(onRecord.out, contains('➖ NOT APPLICABLE'));

    final wrongJob = run(rows, classification: 'code|not_applicable|x|v1\n');
    expect(wrongJob.code, 1,
        reason: 'a verdict about another job does not stand a row down');
  });

  test('a classifier that said `required` does not stand a row down — '
      'the artifact must say not_applicable for THAT job', () {
    final r = run(
      'Tests|success|1 234 tests\n'
      'Coverage|success|62%\n'
      'Tenant isolation|not_applicable|\n',
      classification: 'database|required|database-relevant: x.sql|v3\n'
          'web|not_applicable|no browser path|v3\n',
    );
    expect(r.code, 1, reason: r.out);
    expect(r.out, contains('without the classifier'));
  });

  test('a row of the second database job follows the database verdict, '
      'and is red when that job died', () {
    const manifest = 'Lifecycle|database-lifecycle|step|conditional||drills\n';
    const rows = 'Tests|success|1 234 tests\n'
        'Coverage|success|62%\n'
        'Tenant isolation|not_applicable|\n';
    ({int code, String out}) runSplit(String rows, String? classification) {
      final reportDir = Directory('${_dir.path}/report')..createSync();
      File('${reportDir.path}/a.psv').writeAsStringSync(rows);
      if (classification != null) {
        File('${reportDir.path}/classification.txt')
            .writeAsStringSync(classification);
      }
      final m = File('${_dir.path}/manifest.psv')
        ..writeAsStringSync('$_manifest$manifest');
      final r = Process.runSync(
        'bash',
        ['scripts/quality_report.sh', reportDir.path, m.path],
      );
      reportDir.deleteSync(recursive: true);
      return (code: r.exitCode, out: '${r.stdout}${r.stderr}');
    }

    const verdict = 'database|not_applicable|no database path changed|v1\n';
    final stoodDown =
        runSplit('${rows}Lifecycle|not_applicable|\n', verdict);
    expect(stoodDown.code, 0, reason: stoodDown.out);

    final noVerdict = runSplit('${rows}Lifecycle|not_applicable|\n', null);
    expect(noVerdict.code, 1, reason: noVerdict.out);

    final died = runSplit(rows, verdict);
    expect(died.code, 1, reason: died.out);
    expect(died.out, contains("no row for 'Lifecycle'"));

    final red = runSplit(
      'Tests|success|1\nCoverage|success|62%\n'
      'Tenant isolation|success|41\nLifecycle|failure|\n',
      null,
    );
    expect(red.code, 1, reason: red.out);
    expect(red.out, contains("'Lifecycle' regressed"));
  });

  test('the topology row follows the topology verdict, never the one on the '
      'SQL jobs', () {
    final manifest = File('${_dir.path}/manifest.psv')
      ..writeAsStringSync(
        '${_manifest}Topology|database-topology|step|conditional||stacks\n',
      );
    ({int code, String out}) report(String verdicts) {
      final reportDir = Directory('${_dir.path}/report')..createSync();
      File('${reportDir.path}/a.psv').writeAsStringSync(
        'Tests|success|1 234 tests\n'
        'Coverage|success|62%\n'
        'Tenant isolation|success|41 tables\n'
        'Topology|not_applicable|\n',
      );
      File('${reportDir.path}/classification.txt').writeAsStringSync(verdicts);
      final r = Process.runSync(
        'bash',
        ['scripts/quality_report.sh', reportDir.path, manifest.path],
      );
      reportDir.deleteSync(recursive: true);
      return (code: r.exitCode, out: '${r.stdout}${r.stderr}');
    }

    final own = report(
      'database|required|x.sql|v8\ntopology|not_applicable|no path|v8\n',
    );
    expect(own.code, 0, reason: own.out);

    final borrowed = report(
      'database|not_applicable|no path|v8\ntopology|required|a.dart|v8\n',
    );
    expect(borrowed.code, 1, reason: borrowed.out);
    expect(borrowed.out, contains('without the classifier'));
  });

  test('not_measured passes for a coverage row only on a run without '
      'coverage (a train run); a pull request keeps the gate', () {
    const rows = 'Tests|success|1 234 tests\n'
        'Coverage|not_measured|train run\n'
        'Tenant isolation|success|41 tables\n';
    final train = run(rows, coverage: 'off');
    expect(train.code, 0, reason: train.out);
    expect(train.out, contains('NOT MEASURED'));

    final pullRequest = run(rows);
    expect(pullRequest.code, 1, reason: pullRequest.out);
    expect(pullRequest.out, contains('this run keeps coverage'));

    final notACoverageRow = run(
      'Tests|not_measured|x\nCoverage|success|62%\n'
      'Tenant isolation|success|41 tables\n',
      coverage: 'off',
    );
    expect(notACoverageRow.code, 1, reason: notACoverageRow.out);
  });

  group('not_in_scope', () {
    const manifest =
        '$_manifest'
        'Accessibility|code|tests||test/a11y/,test/lint/contrast_test.dart|screens\n';
    const rows =
        'Tests|success|1 234 tests\n'
        'Coverage|success|62%\n'
        'Tenant isolation|success|41 tables\n'
        'Accessibility|not_in_scope|outside the scope\n';
    // The plan as tool/quality_shard.dart writes it: the shards the computed
    // scope leaves out say skippedByScope.
    String plan({
      String scope = 'gate,money',
      bool reservationsSkipped = true,
      String contrastShard = 'gate',
    }) {
      String shard(String id, List<String> files, {bool skipped = false}) =>
          '{"id":"$id","files":[${files.map((f) => '"$f"').join(',')}],'
          '"skippedByScope":$skipped}';
      return '{"schema":2,"scope":"$scope","shards":['
          '${shard('gate', [if (contrastShard == 'gate') 'test/lint/contrast_test.dart', 'test/lint/x_test.dart'])},'
          '${shard('money', ['test/features/money/a_test.dart'])},'
          '${shard('reservations', ['test/a11y/a_test.dart', if (contrastShard == 'reservations') 'test/lint/contrast_test.dart'], skipped: reservationsSkipped)}'
          ']}';
    }

    test('passes only when every shard its tests live in sits outside the '
        'computed scope and the plan skipped it', () {
      // contrast_test sits in reservations here: every covered file skipped.
      final ok = run(
        rows,
        scope: 'gate,money',
        manifestText: manifest,
        plan: plan(contrastShard: 'reservations'),
      );
      expect(ok.code, 0, reason: ok.out);
      expect(ok.out, contains('NOT IN SCOPE'));
    });

    test('one covered file in a shard that ran (the gate) keeps it red', () {
      final r = run(
        rows,
        scope: 'gate,money',
        manifestText: manifest,
        plan: plan(),
      );
      expect(r.code, 1, reason: r.out);
      expect(r.out, contains('do not leave out every shard'));
    });

    test('a shard the computed scope includes keeps it red, whatever the '
        'plan claims', () {
      final r = run(
        rows,
        scope: 'gate,money,reservations',
        manifestText: manifest,
        plan: plan(contrastShard: 'reservations'),
      );
      expect(r.code, 1, reason: r.out);
    });

    test('a plan that did not skip the shard keeps it red', () {
      final r = run(
        rows,
        scope: 'gate,money',
        manifestText: manifest,
        plan: plan(contrastShard: 'reservations', reservationsSkipped: false),
      );
      expect(r.code, 1, reason: r.out);
    });

    test(
      'a full run, a missing plan or a plan for the full run keeps it red',
      () {
        for (final scope in const ['', 'full']) {
          final full = run(
            rows,
            scope: scope,
            manifestText: manifest,
            plan: plan(contrastShard: 'reservations'),
          );
          expect(full.code, 1, reason: full.out);
        }
        final noPlan = run(rows, scope: 'gate,money', manifestText: manifest);
        expect(noPlan.code, 1, reason: noPlan.out);
        final fullPlan = run(
          rows,
          scope: 'gate,money',
          manifestText: manifest,
          plan: plan(scope: 'full', contrastShard: 'reservations'),
        );
        expect(fullPlan.code, 1, reason: fullPlan.out);
      },
    );

    test('a step row can never be out of scope', () {
      final stepRow = run(
        'Tests|not_in_scope|x\nCoverage|success|62%\n'
        'Tenant isolation|success|41 tables\n'
        'Accessibility|success|8 screens\n',
        scope: 'gate,money',
        manifestText: manifest,
        plan: plan(contrastShard: 'reservations'),
      );
      expect(stepRow.code, 1, reason: stepRow.out);
    });
  });

  test('every artifact lost is red, not an empty green table', () {
    final r = run('');
    expect(r.code, 1);
    expect(r.out, contains('no discipline reported a row'));
  });

  test('every artifact lost is red, not an empty green table', () {
    final r = run('');
    expect(r.code, 1);
    expect(r.out, contains('no discipline reported a row'));
  });
}
