// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3259 — A missing, skipped, failed or VM-only browser run cannot satisfy
// the required browser evidence, even when the VM shard itself succeeds.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/quality_browser_evidence.dart';

String stream({
  String platform = 'chrome',
  bool skipped = false,
  bool done = true,
  String result = 'success',
  List<String> suites = browserSuites,
}) => [
  {'type': 'start'},
  for (final (i, path) in suites.indexed) ...[
    {'type': 'suite', 'suite': {'id': i, 'platform': platform, 'path': path}},
    {'type': 'testStart', 'test': {'id': i, 'suiteID': i, 'name': 'actual run $i'}},
    {'type': 'testDone', 'testID': i, 'result': result, 'skipped': skipped},
  ],
  if (done) {'type': 'done', 'success': result == 'success'},
].map(jsonEncode).join('\n');

void main() {
  test('requires an actual successful completed browser test', () {
    expect(browserEvidenceProblems(stream()), isEmpty);
    // one of the files alone is not the whole proof
    for (final bad in [stream(suites: [browserSuites.first]), stream(suites: [browserSuites.last]), stream(platform: 'vm'), stream(skipped: true), stream(done: false), stream(result: 'failure'), '']) {
      expect(browserEvidenceProblems(bad), isNotEmpty);
    }
  });
}
