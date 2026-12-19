// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5262 — the till firmware's release workflow is started by hand only, and
// its first step refuses to start without the release signing secret. Every
// other job waits for that step; the images come from the CI recipe itself
// (one build, called), each package is signed by the release key only, and
// no key is generated in the release workflow. Only a commit on master is
// signed, and the jobs that read the key run in the protected environment.
//
// Read as YAML: which step comes first and which job waits for which is
// nested structure.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const _file = '.github/workflows/release-till-firmware.yml';
const _refusal = 'Refuse without the release signing secret';

YamlMap _workflow() => loadYaml(File(_file).readAsStringSync()) as YamlMap;
YamlMap _on(YamlMap w) => (w['on'] ?? w[true]) as YamlMap;
YamlMap _jobs(YamlMap w) => w['jobs'] as YamlMap;
List<YamlMap> _steps(YamlMap job) =>
    (job['steps'] as YamlList).cast<YamlMap>();

/// The jobs [id] waits for, directly or through another job.
Set<String> _upstream(YamlMap jobs, String id) {
  final needs = (jobs[id] as YamlMap)['needs'];
  final direct = needs == null
      ? <String>[]
      : needs is String
          ? [needs]
          : (needs as YamlList).cast<String>();
  return {
    for (final n in direct) ...{n, ..._upstream(jobs, n)},
  };
}

Future<ProcessResult> _runRefusal(Map<String, String> env) async {
  final step = _steps(_jobs(_workflow())['gate'] as YamlMap).first;
  return Process.run('bash', ['-c', '${step['run']}'],
      environment: env, includeParentEnvironment: false);
}

void main() {
  test('started by hand only: no schedule, no push, no pull request', () {
    final on = _on(_workflow());
    expect(on.keys, ['workflow_dispatch']);
    expect(on.containsKey('schedule'), isFalse);
    expect(on.containsKey('push'), isFalse);
    expect(on.containsKey('pull_request'), isFalse);
  });

  test('the first step of the run is the refusal, and every job waits for '
      'it', () {
    final jobs = _jobs(_workflow());
    expect(jobs.keys.first, 'gate');
    final first = _steps(jobs['gate'] as YamlMap).first;
    expect(first['name'], _refusal);
    expect((first['env'] as YamlMap)['RELEASE_KEY'],
        r'${{ secrets.TILL_RELEASE_SIGNING_KEY }}');
    for (final id in jobs.keys.where((k) => k != 'gate')) {
      expect(_upstream(jobs, '$id'), contains('gate'),
          reason: '$id starts before the secret was checked');
    }
  });

  test('without the secret the refusal stops with its reason', () async {
    // An absent secret or variable reaches the step as an empty string.
    final none = await _runRefusal({
      'PATH': Platform.environment['PATH']!,
      'RELEASE_KEY': '',
      'RELEASE_KEY_ID': '',
    });
    expect(none.exitCode, isNot(0));
    expect('${none.stdout}', contains('no release signing secret'));

    final devId = await _runRefusal({
      'PATH': Platform.environment['PATH']!,
      'RELEASE_KEY': 'present',
      'RELEASE_KEY_ID': 'deskilo-dev-ci',
    });
    expect(devId.exitCode, isNot(0), reason: 'a development key id passed');

    final ok = await _runRefusal({
      'PATH': Platform.environment['PATH']!,
      'RELEASE_KEY': 'present',
      'RELEASE_KEY_ID': 'deskilo-rel-1',
    });
    expect(ok.exitCode, 0, reason: '${ok.stdout}${ok.stderr}');
  });

  test('the images come from the CI recipe; packages are release-signed '
      'only and no key is generated', () {
    final jobs = _jobs(_workflow());
    expect((jobs['build'] as YamlMap)['uses'],
        './.github/workflows/till-firmware.yml');
    final ci = loadYaml(
            File('.github/workflows/till-firmware.yml').readAsStringSync())
        as YamlMap;
    expect(_on(ci).containsKey('workflow_call'), isTrue);

    final source = File(_file).readAsStringSync();
    final scripts = [
      for (final id in jobs.keys)
        if ((jobs[id] as YamlMap).containsKey('steps'))
          for (final s in _steps(jobs[id] as YamlMap)) '${s['run'] ?? ''}',
    ].join('\n');
    expect(scripts, isNot(contains('genkey')));
    expect(scripts, isNot(contains('genpkey')));
    expect(source, isNot(contains('deskilo-dev')));
    expect(source, isNot(contains('idf.py')),
        reason: 'a second build recipe: call till-firmware.yml instead');
    final packaging = RegExp(r'package_release\.py[^\n]*').allMatches(scripts);
    expect(packaging, isNotEmpty);
    for (final m in packaging) {
      expect(m.group(0), contains('--production'));
    }
    expect(scripts, contains(r'--key-id "$RELEASE_KEY_ID"'));
  });

  test('nothing is published: read-only token, artifact only', () {
    final w = _workflow();
    expect(w['permissions'], {'contents': 'read'});
    final source = File(_file).readAsStringSync();
    for (final publish in ['gh release', 'git push', 'scp ', 'rsync ', 'curl ']) {
      expect(source, isNot(contains(publish)), reason: publish);
    }
  });

  test('only a commit on master is signed, and every job that reads the key '
      'runs in the protected release environment', () {
    final jobs = _jobs(_workflow());
    for (final id in jobs.keys.cast<String>()) {
      final job = jobs[id] as YamlMap;
      final text = job.containsKey('steps')
          ? [for (final s in _steps(job)) '${s['env'] ?? ''}'].join('\n')
          : '';
      if (text.contains('TILL_RELEASE_SIGNING_KEY')) {
        expect(job['environment'], 'till-release', reason: id);
      }
    }
    final pin = _steps(jobs['gate'] as YamlMap)
        .firstWhere((s) => s['id'] == 'source');
    final run = '${pin['run']}';
    expect(run, contains('git/ref/heads/master'));
    expect(run, contains(r'compare/$sha...$head'));
    expect(run.indexOf('compare/'), lessThan(run.indexOf('GITHUB_OUTPUT')),
        reason: 'the commit is checked before it is handed to the build');
  });
}
