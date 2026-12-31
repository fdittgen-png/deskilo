// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Workflow credentials stay outside pull requests and public reports, and
// temporary signing material is removed after success or failure.
// test-inventory: structure is the invariant — these YAML guards control runner authority.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import 'lint_sources.dart';

YamlMap _workflow(String name) =>
    loadYaml(File('.github/workflows/$name.yml').readAsStringSync()) as YamlMap;

YamlMap _mapAt(YamlMap map, String key) => map[key] as YamlMap;

YamlMap _job(String workflow, String job) =>
    _mapAt(_mapAt(_workflow(workflow), 'jobs'), job);

List<YamlMap> _steps(String workflow, String job) =>
    (_job(workflow, job)['steps'] as YamlList).cast<YamlMap>();

YamlMap _step(String workflow, String job, String name) =>
    _steps(workflow, job).singleWhere((step) => step['name'] == name);

void main() {
  test('desktop builds keep release writes in a tag-only artifact job', () {
    for (final entry in {'windows-msi': 'msi', 'macos-app': 'dmg'}.entries) {
      final workflow = _workflow(entry.key);
      expect(workflow['permissions'], {'contents': 'read'});
      final jobs = workflow['jobs'] as YamlMap;
      final build = jobs[entry.value] as YamlMap;
      expect(build['permissions'], isNull);
      final attach = jobs['attach'] as YamlMap;
      expect(attach['needs'], entry.value);
      expect(attach['if'], "startsWith(github.ref, 'refs/tags/v')");
      expect(attach['permissions'], {'contents': 'write'});
      expect(
        ((attach['steps'] as YamlList).first as YamlMap)['uses'],
        startsWith('actions/download-artifact@'),
      );
    }
  });

  test('Windows signing never loads certificates on a pull request', () {
    final signing = _steps('windows-msi', 'msi').where(
      (step) =>
          step['env'] is YamlMap &&
          (step['env'] as YamlMap).containsKey('PFX_B64'),
    );
    expect(signing, hasLength(2));
    for (final step in signing) {
      expect(step['if'], "github.event_name != 'pull_request'");
    }
    final cleanup = _step(
      'windows-msi',
      'msi',
      'Clean up the signing certificate',
    );
    expect(cleanup['if'], 'always()');
    expect(
      cleanup['run'],
      allOf(contains('Remove-Item'), contains('codesign.pfx')),
    );
  });

  test('the Android upload keystore is removed on failure too', () {
    final cleanup = _step(
      'play-internal',
      'build-and-upload',
      'Clean up keystore',
    );
    expect(cleanup['if'], 'always()');
    expect(
      cleanup['run'],
      allOf(contains('upload-keystore.p12'), contains('key.properties')),
    );
  });

  test('dictionary writes are confined to its refresh job', () {
    final workflow = _workflow('dictionary-refresh');
    expect(workflow['permissions'], {'contents': 'read'});
    final permissions = _mapAt(
      _job('dictionary-refresh', 'refresh'),
      'permissions',
    );
    expect(permissions['contents'], 'write');
    expect(permissions['pull-requests'], 'write');
    expect(permissions['actions'], 'write');
    expect(permissions['packages'], 'read');
  });

  test('the public doctor report excludes stderr', () {
    final run =
        _step('instance-doctor', 'doctor', 'Examine the project')['run']
            as String;
    expect(run, contains('--public > doctor.txt'));
    expect(run, isNot(contains('2>&1')));
  });

  test('an unconfigured instance doctor says so on a scheduled run', () {
    // #3871 -- run the gate step's own script with the secrets empty.
    // 19 Dec 2026: the schedule no longer ends red without the secrets (an
    // owner step held master red); it ends with a notice and examines nothing.
    final run =
        _step('instance-doctor', 'doctor', 'Are the secrets there')['run']
            as String;
    final dir = Directory.systemTemp.createTempSync('doctor_gate');
    try {
      ProcessResult gate(String event, {String token = '', String ref = ''}) {
        File('${dir.path}/out').writeAsStringSync('');
        File('${dir.path}/summary').writeAsStringSync('');
        return Process.runSync(
          'bash',
          ['-c', run],
          environment: {
            'TOKEN': token,
            'REF': ref,
            'GITHUB_EVENT_NAME': event,
            'GITHUB_OUTPUT': '${dir.path}/out',
            'GITHUB_STEP_SUMMARY': '${dir.path}/summary',
          },
        );
      }

      final scheduled = gate('schedule');
      expect(scheduled.exitCode, 0, reason: 'a schedule without secrets');
      expect('${scheduled.stdout}', contains('::notice::'));
      expect('${scheduled.stdout}', contains('examined nothing'));
      expect(
        File('${dir.path}/out').readAsStringSync(),
        contains('ready=false'),
        reason: 'nothing is examined without the secrets',
      );
      // A manual run may still explain and stop.
      final manual = gate('workflow_dispatch');
      expect(manual.exitCode, 0);
      expect(
        File('${dir.path}/summary').readAsStringSync(),
        contains('not configured'),
      );
      // Configured: ready, whatever the event.
      final configured = gate('schedule', token: 't', ref: 'r');
      expect(configured.exitCode, 0);
      expect(File('${dir.path}/out').readAsStringSync(), contains('ready=true'));
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  test('the Edge deployment CLI is the replay\'s: one pinned, cached install', () {
    final setup = _step(
      'edge-functions',
      'functions',
      'Install the pinned deployment CLI',
    );
    expect(setup['if'], "steps.gate.outputs.ready == 'true'");
    // #3473 -- both go through the one composite (cache first, checksum
    // verified), never a download of their own
    expect(setup['uses'], './.github/actions/supabase-cli');
    final replay = _steps('quality', 'database').singleWhere(
      (step) => step['uses'] == './.github/actions/supabase-cli',
    );
    expect(replay['if'], "env.DB_REQUIRED == 'true'");
    for (final step in [..._steps('quality', 'database')]) {
      expect(
        (step['uses'] as String? ?? '').startsWith('supabase/setup-cli@'),
        isFalse,
      );
    }
    final deploy =
        _step('edge-functions', 'functions', 'Deploy')['run'] as String;
    expect(deploy, isNot(contains('releases/latest')));
  });

  test('the toolchain installs are pinned, cached and checksum-verified', () {
    final cli = File('scripts/install_supabase_cli.sh').readAsStringSync();
    expect(cli, contains('version=2.118.0'));
    expect(cli, matches(RegExp(r'archive_sha=[0-9a-f]{64}')));
    expect(cli, matches(RegExp(r'binary_sha=[0-9a-f]{64}')));
    final cliAction = File('.github/actions/supabase-cli/action.yml')
        .readAsStringSync();
    expect(cliAction, contains('actions/cache@'));
    expect(cliAction, contains('toolchain-supabase-cli-2.118.0-'));
    final denoAction =
        File('.github/actions/deno/action.yml').readAsStringSync();
    expect(denoAction, contains('actions/cache@'));
    expect(denoAction, contains('deno-version: 2.9.8'));
    expect(denoAction, isNot(contains('v2.x')));
    expect(denoAction, contains('verify_cached_deno.sh clear'));
    expect(denoAction, contains('verify_cached_deno.sh check'));
    expect(
      File('scripts/verify_cached_deno.sh').readAsStringSync(),
      matches(RegExp(r'expected=[0-9a-f]{64}')),
    );
    final gitleaks = File('scripts/install_gitleaks.sh').readAsStringSync();
    expect(gitleaks, contains('checksum mismatch'));
  });

  test(
    'the required gate scans the complete PR range in a job of its own',
    () {
      final steps = _steps('quality', 'secrets');
      final checkout = steps.first;
      expect(_mapAt(checkout, 'with')['fetch-depth'], 0);
      final scan = steps.singleWhere(
        (step) =>
            step['name'] == 'Scan the current tree and every commit in the PR',
      );
      expect(
        _mapAt(scan, 'env')['SCAN_BASE'],
        r'${{ github.event.pull_request.base.sha }}',
      );
      expect(
        _mapAt(scan, 'env')['SCAN_HEAD'],
        r'${{ github.event.pull_request.head.sha }}',
      );
      // what a batch leaves out is asked of the host, for a branch of this
      // repository only, and with rights that read
      expect(_mapAt(scan, 'env')['SCAN_BRANCH'], r'${{ github.head_ref }}');
      expect(
        _mapAt(scan, 'env')['SCAN_REPOSITORY'],
        r'${{ github.event.pull_request.head.repo.full_name }}',
      );
      expect(_mapAt(_job('quality', 'secrets'), 'permissions').values.toSet(), {
        'read',
      });
      expect(
        scan['run'],
        allOf(
          contains('scripts/secret_scan_check.sh'),
          contains('scripts/secret_scan.sh'),
        ),
      );
      // no package of the change is set up or run in the job that scans it
      expect(
        steps.map((step) => '${step['uses'] ?? ''}'),
        everyElement(anyOf(isEmpty, startsWith('actions/checkout@'), startsWith('actions/cache@'))),
      );
    },
  );

  test('the whole history is scanned once a week, and nothing waits for it', () {
    final workflow = _workflow('secret-history');
    expect(
      File('.github/workflows/secret-history.yml').readAsStringSync(),
      matches(RegExp(r"schedule:\n\s+- cron: '\d+ \d+ \* \* \d'")),
    );
    final triggers = (workflow['on'] ?? workflow[true]) as YamlMap;
    expect(triggers.keys, unorderedEquals(['schedule', 'workflow_dispatch']));
    final steps = _steps('secret-history', 'history');
    expect(_mapAt(steps.first, 'with')['fetch-depth'], 0);
    expect(steps.last['run'], contains('scripts/secret_scan.sh --history'));
  });

  test('action update automation has a bounded PR queue', () {
    final config =
        loadYaml(File('.github/dependabot.yml').readAsStringSync()) as YamlMap;
    final update = (config['updates'] as YamlList).cast<YamlMap>()
        .singleWhere((item) => item['package-ecosystem'] == 'github-actions');
    expect(update['package-ecosystem'], 'github-actions');
    expect(update['open-pull-requests-limit'], 1);
    expect(update['groups'], contains('actions'));
  });

  test('action update automation never proposes a major version', () {
    final config =
        loadYaml(File('.github/dependabot.yml').readAsStringSync()) as YamlMap;
    final update = (config['updates'] as YamlList).cast<YamlMap>()
        .singleWhere((item) => item['package-ecosystem'] == 'github-actions');
    final ignore = (update['ignore'] as YamlList).single as YamlMap;
    expect(ignore['dependency-name'], '*');
    expect(ignore['update-types'], ['version-update:semver-major']);
  });

  test('the Pub pilot keeps one root lockfile update open without exclusions', () {
    final config =
        loadYaml(File('.github/dependabot.yml').readAsStringSync()) as YamlMap;
    final updates = (config['updates'] as YamlList).cast<YamlMap>();
    final update = updates.singleWhere((item) => item['package-ecosystem'] == 'pub');
    expect(update['directory'], '/');
    expect(update['directories'], isNull);
    expect(update['open-pull-requests-limit'], 1);
    // The value must be one the ecosystem accepts: a refused value makes the
    // whole file invalid, and the Actions entry stops with it (#3755).
    expect(update['versioning-strategy'], 'increase-if-necessary');
    expect(
      update['versioning-strategy'],
      isIn(const ['auto', 'increase', 'increase-if-necessary', 'widen']),
    );
    expect(update['schedule'], {'interval': 'weekly'});
    expect(update['cooldown'], {'default-days': 7});
    // Name filters also restrict security updates; the pilot must not add one.
    expect(update['allow'], isNull);
    expect(update['ignore'], isNull);
    expect(update['groups'], isNull);
  });

  test('the workflow report has read-only authority and no persisted token', () {
    final workflow = _workflow('workflow-security');
    expect(workflow['permissions'], {'contents': 'read'});
    final job = _job('workflow-security', 'audit');
    expect(job['permissions'], isNull);
    final checkout = _steps('workflow-security', 'audit').first;
    expect(_mapAt(checkout, 'with')['persist-credentials'], isFalse);
  });

  test('every Gradle build takes the digest-pinned Gradle, with a stated '
      'dependency-cache policy', () {
    // #3473 -- a cache inside a composite escapes the cache lint, so it is
    // pinned here: what it may carry, and which job may save it.
    final action = File('.github/actions/gradle-cache/action.yml')
        .readAsStringSync();
    final doc = loadYaml(action) as YamlMap;
    final steps = ((doc['runs'] as YamlMap)['steps'] as YamlList).cast<YamlMap>();
    final caches = steps.where((s) => '${s['uses']}'.startsWith('actions/cache'));
    expect(caches, hasLength(3));
    final paths = caches.map((s) => (s['with'] as YamlMap)['path']).toSet();
    expect(paths, {
      '~/.cache/deskilo-toolchain/gradle',
      '~/.gradle/caches',
    }, reason: 'the verified archive and the dependency cache, separate '
        'entries; never a build tree');
    for (final s in caches) {
      final key = '${(s['with'] as YamlMap)['key']}';
      expect(key, contains('runner.arch'));
      expect(key, contains('gradle-wrapper.properties'));
      expect(key, isNot(matches('head_ref|pull_request|run_id|run_number|run_attempt')));
    }
    expect(
      steps.singleWhere((s) => s['name'].toString().startsWith('Verify the Gradle'))['run'],
      contains('scripts/install_gradle.sh'),
    );
    // the policy per caller; every workflow that builds an apk or a bundle
    const policy = {
      'android-boot': "\${{ github.ref == 'refs/heads/master' && 'save' || 'restore' }}",
      'dev-apk': 'none',
      'fdroid-foss': 'restore',
      'fdroid-release': 'none',
      'play-internal': 'none',
    };
    for (final f in filesWithExtension('.github/workflows', '.yml')) {
      final text = f.readAsStringSync();
      if (!RegExp(r'flutter build (apk|appbundle)').hasMatch(text)) continue;
      final stem = f.uri.pathSegments.last.replaceAll('.yml', '');
      expect(policy.containsKey(stem), isTrue,
          reason: '$stem builds with Gradle: give it a policy here');
      final jobs = _workflow(stem)['jobs'] as YamlMap;
      final uses = [
        for (final j in jobs.values)
          for (final s in ((j as YamlMap)['steps'] as YamlList).cast<YamlMap>())
            if (s['uses'] == './.github/actions/gradle-cache') s,
      ];
      expect(uses, hasLength(1), reason: '$stem: one pinned Gradle step');
      expect(_mapAt(uses.single, 'with')['dependencies'], policy[stem]);
      // the action exists only in a ref that holds it: the step is guarded by
      // an output set from the checked-out tree, and warns when it is absent
      expect(uses.single['if'], 'steps.gradle_pin.outputs.present == \'true\'');
      final all = [
        for (final j in jobs.values)
          for (final st in ((j as YamlMap)['steps'] as YamlList).cast<YamlMap>()) st,
      ];
      final probe = all.singleWhere((st) => st['id'] == 'gradle_pin');
      expect(all.indexOf(probe), lessThan(all.indexOf(uses.single)));
      expect('${probe['run']}', contains('.github/actions/gradle-cache/action.yml'));
      expect('${probe['run']}', contains('::warning::'));
    }
    // no workflow whose output is installed or signed restores dependency state
    for (final stem in ['dev-apk', 'play-internal', 'fdroid-release']) {
      expect(policy[stem], 'none');
    }
    expect(action, isNot(contains('steps.pin.')),
        reason: 'the composite has no fallback of its own: it cannot run in '
            'a ref that lacks it');
  });
}
