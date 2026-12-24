// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The order of the web build: the build moves into its folder before anything
// reads it, and what is checked and kept as the artifact is what is published.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// The steps of the job `build`, in order, as one text each.
List<String> _steps() {
  final yml = loadYaml(File('.github/workflows/web.yml').readAsStringSync()) as YamlMap;
  final build = (yml['jobs'] as YamlMap)['build'] as YamlMap;
  return [for (final step in build['steps'] as YamlList) '$step'];
}

void main() {
  test('each step of the web build comes after what it needs', () {
    final all = _steps().join('\n');
    var from = 0;
    for (final part in const [
      'flutter build web',
      'node tool/web/versioned_build.mjs',
      'cp build/web/index.html build/web/404.html',
      'dart run tool/task_tool_manifest.dart',
      'node tool/web/task_offline_probe.mjs',
      'node tool/web/first_load_trace.mjs',
      'node tool/web/size_budget_check.mjs',
      r'deskilo-web-${{ steps.source.outputs.sha }}',
      'actions/upload-pages-artifact',
    ]) {
      final at = all.indexOf(part, from);
      expect(at, isNonNegative, reason: '$part is missing, or comes before its turn');
      from = at + part.length;
    }
  });
}
