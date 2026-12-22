// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bundles of a shard are cut by what each file took in a complete run
// (tool/test_bundles/weights.dart): what the table says, what a file it does
// not name weighs, and how the table comes out of a run's streams.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/test_bundles/scan.dart';
import '../../tool/test_bundles/weights.dart';

const _long = 'test/ux/long_walk_test.dart';
const _short = 'test/ux/short_test.dart';

/// A stream of two files: [_long] loads for 9 s, sets up for 2 s and tests for
/// 58.4 s beside [_short], whose only test takes 1.5 s.
String _stream() => [
  {'type': 'start', 'time': 0},
  for (final (id, path) in [(0, '/work/repo/$_long'), (1, _short)])
    {
      'type': 'suite',
      'suite': {'id': id, 'platform': 'vm', 'path': path},
      'time': 0,
    },
  for (final (id, suite, name, from, to) in [
    (1, 0, 'loading $_long', 0, 9000),
    (2, 0, '(setUpAll)', 9000, 11000),
    (3, 0, 'walks every page', 11000, 69400),
    (4, 1, 'adds', 11000, 12500),
  ]) ...[
    {
      'type': 'testStart',
      'test': {'id': id, 'name': name, 'suiteID': suite},
      'time': from,
    },
    {'type': 'testDone', 'testID': id, 'result': 'success', 'time': to},
  ],
  {'type': 'done', 'success': true, 'time': 69400},
].map(jsonEncode).join('\n');

void main() {
  test('a listed file weighs what it took; an unlisted one what its length '
      'suggests, below every listed file', () {
    final weights = TestWeights.parse('# a comment\n\n60 $_long\n5 $_short\n');
    expect(weights.of(_long, 4000), 60000);
    expect(weights.of(_short, 90000), 5000);
    expect(weights.of('test/new_test.dart', 8000), 1000);
    expect(weights.of('test/new_and_large_test.dart', 400000), 4000);
    expect(weights.of('test/empty_test.dart', 0), 1);
  });

  test('without a table every file is estimated', () {
    expect(TestWeights.parse('').of(_long, 8000), 1000);
  });

  test('a file took what its own tests and its set-up took, not its load', () {
    final took = measuredSeconds([_stream()]);
    expect(took[_long], closeTo(60.4, 0.001));
    expect(took[_short], closeTo(1.5, 0.001));
  });

  test('the table lists the files from five seconds on, by path, and reads '
      'back the same', () {
    final text = secondsTable({...measuredSeconds([_stream()]), 'test/a_test.dart': 5});
    expect(text.split('\n').where((l) => l.isNotEmpty && !l.startsWith('#')), [
      '5 test/a_test.dart',
      '60 $_long',
    ]);
    expect(TestWeights.parse(text).of(_long, 4000), 60000);
  });

  test('a long file shares its bundle with few others', () {
    final files = [for (var i = 0; i < 40; i++) 'test/ux/f${i + 10}_test.dart'];
    final weights = TestWeights.parse('60 ${files[7]}\n');
    int length(String file) => 8000;
    final bundles = chunk(files, 4, (f) => weights.of(f, length(f)));
    final long = bundles.singleWhere((b) => b.contains(files[7]));
    expect(long.length, lessThan(10));
    expect(bundles.expand((b) => b), files);
  });

  test('what is expected to run longest starts first; equals keep their order', () {
    expect(
      longestFirst({'a': 1000, 'bundle_0': 90000, 'long': 90000, 'b': 1000, 'c': 7000}),
      ['bundle_0', 'long', 'c', 'a', 'b'],
    );
    expect(longestFirst(const {}), isEmpty);
  });

  test('bundles of neighbouring files start in different rounds, each bundle '
      'once', () {
    expect(neighboursApart(9, 3), [0, 3, 6, 1, 4, 7, 2, 5, 8]);
    expect(neighboursApart(8, 4), [0, 2, 4, 6, 1, 3, 5, 7]);
    // An uneven number, fewer bundles than processes, one process and none.
    expect(neighboursApart(7, 3), [0, 3, 6, 1, 4, 2, 5]);
    expect(neighboursApart(2, 4), [0, 1]);
    expect(neighboursApart(3, 1), [0, 1, 2]);
    expect(neighboursApart(0, 3), isEmpty);
  });

  test('the committed table can be read', () {
    final lines = File('tool/test_bundles/seconds.txt').readAsLinesSync();
    final listed = lines.where((l) => !l.startsWith('#'));
    expect(listed, isNotEmpty);
    expect(listed, everyElement(matches(RegExp(r'^\d+ test/\S+_test\.dart$'))));
  });
}
