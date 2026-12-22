// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a failed release leg says about itself: its cause, taken from the log
// of 29 Nov 2026 as it was, and one issue for one problem.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _apple = 'Release train (alpha): 1 leg(s) failed — apple';

/// Runs the cause script with [log] on its input.
String _cause(String log) {
  final dir = Directory.systemTemp.createTempSync('failure-cause');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File('${dir.path}/log')..writeAsStringSync(log);
  final r = Process.runSync('bash', ['-c', r'bash scripts/ci/failure_cause.sh < "$1"', '_', file.path],
      stdoutEncoding: utf8);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return r.stdout as String;
}

/// Runs the issue script while the issues [open] exist; answers what it sent.
({int code, String sent}) _report(String title, {String? end, String open = '[]'}) {
  final dir = Directory.systemTemp.createTempSync('one-open-issue');
  addTearDown(() => dir.deleteSync(recursive: true));
  File('${dir.path}/gh').writeAsStringSync(r'''
#!/usr/bin/env bash
if [ "$2" = list ]; then cat "$FIX/open"; else echo "$2 $3" >> "$FIX/sent"; fi
''');
  Process.runSync('chmod', ['+x', '${dir.path}/gh']);
  File('${dir.path}/open').writeAsStringSync(open);
  final r = Process.runSync('bash', ['scripts/ci/one_open_issue.sh', title, 'body.md', ?end],
      environment: {'GH': '${dir.path}/gh', 'FIX': dir.path});
  final sent = File('${dir.path}/sent');
  return (code: r.exitCode, sent: sent.existsSync() ? sent.readAsStringSync().trim() : '');
}

void main() {
  test('the saved log yields the agreement message, without the noise around it', () {
    final cause = _cause(File('test/tool/fixtures/release_train_apple_agreement.txt').readAsStringSync());
    expect(cause, contains('A required agreement is missing or has expired.'));
    expect(cause, isNot(contains('Process completed with exit code')));
    expect(cause, isNot(contains('fastlane 2.242.0 is available')));
    expect(cause, isNot(contains('2026-11-29T')), reason: 'the time stamps are stripped');
  });

  test('an error line is kept, colours are stripped, a log without a cause is silent', () {
    expect(
      _cause('2026-12-01T10:00:00.1234567Z ##[error]version code 12 was already used\n'
          '2026-12-01T10:00:01.1234567Z ##[error]Process completed with exit code 1.\n'
          '2026-12-01T10:00:02.1234567Z \x1b[31m[!] red\x1b[0m\n'),
      '##[error]version code 12 was already used\n[!] red\n',
    );
    expect(_cause('2026-12-01T10:00:00.1234567Z all quiet\n'), isEmpty);
  });

  test('a second failure of the same leg comments on the open issue', () {
    final again = _report(_apple,
        end: 'leg(s) failed — apple',
        open: '[{"number": 9, "title": "Release train (beta): 1 leg(s) failed — apple"},'
            '{"number": 8, "title": "Release train (alpha): 2 leg(s) failed — android apple"}]');
    expect(again.code, 0);
    expect(again.sent, 'comment 9');
  });

  test('another leg, or no open issue, opens one', () {
    final other = _report(_apple,
        end: 'leg(s) failed — apple',
        open: '[{"number": 8, "title": "Release train (alpha): 1 leg(s) failed — web"}]');
    expect(other.sent, startsWith('create'));
    expect(_report(_apple).sent, startsWith('create'));
  });

  test('a list that could not be read opens nothing', () {
    final r = _report(_apple, open: '<html>');
    expect(r.code, isNot(0));
    expect(r.sent, isEmpty);
  });

  test('the release train and the doctor use the two scripts', () {
    final train = File('.github/workflows/release-train.yml').readAsStringSync();
    expect(train, contains('scripts/ci/failure_cause.sh'));
    expect(train, contains('scripts/ci/one_open_issue.sh'));
    expect(train, isNot(contains('gh issue create')));
    final doctor = File('.github/workflows/instance-doctor.yml').readAsStringSync();
    expect(doctor, contains('scripts/branch_protection.sh verify'));
    expect('scripts/ci/one_open_issue.sh'.allMatches(doctor), hasLength(2));
    expect(doctor, isNot(contains('gh issue create')));
  });
}
