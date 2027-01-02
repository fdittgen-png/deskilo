// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The text of a batch becomes the text of its commit on master, and each "Closes" in it closes an issue. So it names the
// commits of the batch alone, not those that came in with a merge of master.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('batch-text'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// Runs [script] in the made-up repository and answers what it prints.
  String bash(String script) {
    final r = Process.runSync(
      'bash',
      ['-c', 'set -eu\n$script'],
      workingDirectory: dir.path,
      environment: {
        for (final who in ['AUTHOR', 'COMMITTER']) ...{'GIT_${who}_NAME': 'a', 'GIT_${who}_EMAIL': 'a@example.test'},
        'GIT_CONFIG_GLOBAL': '/dev/null',
      },
    );
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    return (r.stdout as String).trim();
  }

  test('a batch names its own commits, not those of master, of the batch before or of a merge', () {
    final text = File('tool/factory/lead/autopilot.sh').readAsStringSync();
    final own = RegExp(r'^own_commits\(\) \{.*?^\}', multiLine: true, dotAll: true).firstMatch(text)![0]!;
    final named = bash('''
git init -q -b master .
c() { echo "\$1" > "\$2"; git add .; git commit -q -m "\$1"; }
c start start
git checkout -q -b int; c 'feat: of the batch before' before; before=\$(git rev-parse HEAD)
git checkout -q master; c 'v3 batch 1: all of it' squash
git checkout -q int; git merge -q -s ours -m bridge master; c 'fix: own, before master came in' one
git checkout -q master; c 'fix: of another pull request' other
git checkout -q int; git merge -q -m 'merge master' master; c 'fix: own, after it' two
git update-ref refs/remotes/origin/master master
$own
git log --no-walk=unsorted --format=%s \$(own_commits "\$before" int)
''');
    expect(named.split('\n'), unorderedEquals(['fix: own, before master came in', 'fix: own, after it']));
  });
}
