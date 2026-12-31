// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The order of the web build: the build moves into its folder before anything
// reads it, and what is checked and kept as the artifact is what is published.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// The workflow [name] as a map.
YamlMap _workflow(String name) => loadYaml(File('.github/workflows/$name').readAsStringSync()) as YamlMap;

/// The jobs of the web build.
final _jobs = _workflow('web.yml')['jobs'] as YamlMap;

/// The steps of the job `build`, in order, as one text each.
List<String> _steps() => _stepsOf(_jobs['build'] as YamlMap);

/// The steps of [job], in order, as one text each.
List<String> _stepsOf(YamlMap job) => [for (final step in job['steps'] as YamlList) '$step'];

/// Fails unless [text] names each of [parts], one after the other.
void _expectInOrder(String text, List<String> parts) {
  var from = 0;
  for (final part in parts) {
    final at = text.indexOf(part, from);
    expect(at, isNonNegative, reason: '$part is missing, or comes before its turn');
    from = at + part.length;
  }
}

void main() {
  test('each step of the web build comes after what it needs', () {
    _expectInOrder(_steps().join('\n'), const [
      'flutter build web',
      'node tool/web/versioned_build.mjs',
      'cp build/web/index.html build/web/404.html',
      'dart run tool/task_tool_manifest.dart',
      'node tool/web/task_offline_probe.mjs',
      'node tool/web/task_offline_probe.mjs --site build/web',
      'node tool/web/first_load_trace.mjs',
      'node tool/web/size_budget_check.mjs',
      'node tool/web/slow_start_probe.mjs',
      'node tool/web/demo_smoke.mjs',
      r'deskilo-web-${{ steps.source.outputs.sha }}',
      'node tool/web/earlier_builds.mjs plan',
      'node tool/web/earlier_builds.mjs publish',
      'actions/upload-pages-artifact',
    ]);
  });

  test('the package of the site is laid out by the tools of the dispatched revision', () {
    final jobs = _workflow('godaddy-site.yml')['jobs'] as YamlMap;
    final build = jobs['build'] as YamlMap;
    _expectInOrder(_stepsOf(build).join('\n'), const [
      r'ref: ${{ steps.source.outputs.sha }}',
      'flutter build web',
      r'ref: ${{ github.sha }}, path: source, persist-credentials: false',
      'node source/tool/web/versioned_build.mjs',
      'node source/tool/web/versioned_entry.mjs',
      'source/tool/task_tool_manifest.dart build/web',
      'actions/upload-artifact',
    ]);
    for (final job in ['build', 'package', 'browser']) {
      expect((jobs[job] as YamlMap)['permissions'], {'contents': 'read'}, reason: '$job publishes nothing');
    }
    _expectInOrder(_stepsOf(jobs['package'] as YamlMap).join('\n'), const [
      'node source/tool/site/build_site.mjs --web web --out site/public',
      'bash source/scripts/godaddy_site_smoke.sh',
      'bash source/scripts/godaddy_site_smoke_refuses.sh',
      'name: site-branch',
    ]);
    _expectInOrder(_stepsOf(jobs['browser'] as YamlMap).join('\n'), const [
      'name: site-branch',
      'node --test source/tool/web/two_builds_test.mjs',
      'node source/tool/web/task_offline_probe.mjs --site site/public --base /app/',
    ]);
    final publish = jobs['publish'] as YamlMap;
    expect(publish['needs'], ['build', 'package', 'browser'], reason: 'nothing is pushed that was not tried');
    expect(publish['if'], 'inputs.push == true');
    _expectInOrder(_stepsOf(publish).join('\n'), const [
      'name: site-branch',
      'git add -A -- public build web',
      'git push origin',
      'gh release upload',
    ]);
    // A library of somebody else may alter what stands in its own job: it never stands where the package is made or pushed.
    for (final job in ['package', 'publish']) {
      final steps = _stepsOf(jobs[job] as YamlMap);
      expect(steps.where((s) => s.contains('uses: ') && !s.contains('uses: actions/')), isEmpty, reason: job);
      expect(steps.where((s) => s.contains('npm ') || s.contains('npx ')), isEmpty, reason: job);
    }
  });

  test('only the build may read earlier runs, and it may write nothing', () {
    expect((_jobs['build'] as YamlMap)['permissions'], {'contents': 'read', 'actions': 'read'});
    expect((_jobs['deploy'] as YamlMap).containsKey('permissions'), isFalse);
    expect((_workflow('web.yml')['permissions'] as YamlMap).containsKey('actions'), isFalse);
    expect(
      (_workflow('release-train.yml')['permissions'] as YamlMap)['actions'],
      'read',
      reason: 'a called workflow never gets more than its caller has: without it the train does not start',
    );
  });

  test('earlier builds are fetched only for a publication', () {
    final step = _steps().singleWhere((s) => s.contains('earlier_builds.mjs plan'));
    expect(step, contains('inputs.deploy == true'));
  });

  test('a commit from before the folders can still be built and published', () {
    for (final script in const ['versioned_build.mjs', 'slow_start_probe.mjs', 'demo_smoke.mjs', 'earlier_builds.mjs']) {
      final step = _steps().singleWhere((s) => s.contains('node tool/web/$script'));
      expect(step, contains("hashFiles('tool/web/$script') != ''"));
    }
  });
}
