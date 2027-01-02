// SPDX-License-Identifier: AGPL-3.0-or-later
//
// gh 2.108 prints no log that has colours in it unless it is told to. A script that reads the logs of a run then got nothing
// and took a fault of the runner for a red of the change. An older gh refuses the option, so each script asks first.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Stands in for gh: one run with one failed job. With NEW_GH it refuses the log without the option, else the option itself.
const _gh = r'''#!/bin/bash
all="$*"
case "$all" in
  *--help*) [ -n "$NEW_GH" ] && echo "      --allow-escape-sequences[=true|false]   Allow"; exit 0 ;;
esac
case "$all" in *--allow-escape-sequences*) with=1 ;; *) with= ;; esac
if [ -n "$NEW_GH" ]; then
  case "$all" in */logs*) [ -n "$with" ] || { echo "the response contains terminal escape sequences" >&2; exit 1; } ;; esac
elif [ -n "$with" ]; then echo "unknown flag" >&2; exit 1; fi
case "$all" in
  */logs*) printf '2027-01-01T10:00:00.0000000Z ##[group]❌ /home/runner/work/deskilo/deskilo/build/test_bundles/core_1.dart: test/core/a_test.dart one is two (failed)\n'
           printf '2027-01-01T10:00:01.0000000Z \033[31mThe runner has received a shutdown signal\033[0m\n' ;;
  *"run view"*'"\(.databaseId)\t'*) printf '11\tquality · test · core\n' ;;
  *"run view"*'length>0'*) echo false ;;
  *"run view"*) echo 11 ;;
esac
''';

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('ci-logs');
    File('${dir.path}/gh').writeAsStringSync(_gh);
    Process.runSync('chmod', ['+x', '${dir.path}/gh']);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Runs the function [name] of the script at [path] alone, with the line that asks gh before it.
  String call(String path, String name, String arguments, {required bool newGh}) {
    final text = File(path).readAsStringSync();
    final ask = RegExp(r'^RAW=.*$', multiLine: true).firstMatch(text)![0]!;
    final body = RegExp('^$name\\(\\) \\{.*?^\\}', multiLine: true, dotAll: true).firstMatch(text)![0]!;
    final r = Process.runSync(
      'bash',
      ['-c', '$ask\n$body\n$name $arguments && echo "[yes]"'],
      environment: {'PATH': '${dir.path}:${Platform.environment['PATH']}', if (newGh) 'NEW_GH': '1'},
    );
    return '${r.stdout}${r.stderr}';
  }

  for (final newGh in [true, false]) {
    final which = newGh ? 'a gh that holds back colours' : 'an older gh';
    test('the merge queue names the failed test with $which', () {
      final said = call('tool/factory/lead/merge_queue.sh', 'failing_ids', '7', newGh: newGh);
      expect(said, contains('test/core/a_test.dart one is two'));
      expect(said, isNot(contains('job:')));
    });
  }

  // Every place that reads the log of a job, by name: a new one belongs here.
  for (final path in ['tool/factory/lead/merge_queue.sh', 'tool/factory/lead/autopilot.sh', 'scripts/ci_timings.sh']) {
    test('$path reads no log without the answer of gh', () {
      final reads = File(path).readAsLinesSync().where((l) => l.contains(RegExp(r'actions/jobs/\$\w+/logs"')));
      expect(reads, isNotEmpty);
      expect(reads.where((l) => !l.contains(r'/logs" $RAW ')), isEmpty);
    });
  }

  test('red.py asks gh as well', () {
    final text = File('tool/factory/lane/red.py').readAsStringSync();
    expect(text, contains(r"f'{REPO}/{path}', *RAW]"));
  });
}
