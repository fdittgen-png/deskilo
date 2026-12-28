// SPDX-License-Identifier: AGPL-3.0-or-later
// Verify the required browser run independently from the VM shard stream.
import 'dart:convert';
import 'dart:io';

import 'quality_rows/rows.dart';

/// The files the browser step runs: each has to be loaded once on Chrome and pass whole.
const browserSuites = [
  'test/browser/deployment_base_web_test.dart',
  'test/browser/till_offline_store_web_test.dart',
];

List<String> browserEvidenceProblems(String stream) {
  final run = readRun(stream);
  final problems = [...run.violations];
  if (!run.completed || !run.success || run.testsFailed != 0 || run.suites.length != browserSuites.length ||
      browserSuites.any((s) => (run.suites[s]?.passed ?? 0) < 1 || run.suites[s]!.skipped != 0)) {
    problems.add('browser test did not run and pass completely');
  }
  final onChrome = <String>{};
  var suiteEvents = 0;
  for (final line in const LineSplitter().convert(stream)) {
    try {
      final event = jsonDecode(line);
      if (event is Map && event['type'] == 'suite' && event['suite'] is Map) {
        suiteEvents++;
        final data = event['suite'] as Map;
        if (data['platform'] == 'chrome') onChrome.addAll(browserSuites.where('${data['path']}'.endsWith));
      }
    } on FormatException {
      // readRun reports malformed lines as violations.
    }
  }
  if (onChrome.length != browserSuites.length || suiteEvents != browserSuites.length) {
    problems.add('a browser suite was not loaded once on Chrome');
  }
  return problems;
}

void main(List<String> args) {
  if (args.length != 1 || !File(args.single).existsSync()) {
    stderr.writeln('browser test evidence is missing');
    exitCode = 1;
    return;
  }
  final problems = browserEvidenceProblems(File(args.single).readAsStringSync());
  if (problems.isNotEmpty) {
    stderr.writeln(problems.join('\n'));
    exitCode = 1;
  }
}
