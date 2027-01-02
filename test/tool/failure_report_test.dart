// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a failed release leg says about itself: its cause, taken from the log
// of 29 Nov 2026 as it was, and one issue for one problem.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _apple = 'Release train (alpha): 1 leg(s) failed — apple';

/// What the release train writes about one failed job, by its own lines. [gh] answers in place of gh.
String _leg(String gh) {
  final dir = Directory.systemTemp.createTempSync('failed-leg');
  addTearDown(() => dir.deleteSync(recursive: true));
  File('${dir.path}/gh').writeAsStringSync('#!/usr/bin/env bash\n$gh');
  File('${dir.path}/sleep').writeAsStringSync('#!/usr/bin/env bash\n');
  Process.runSync('chmod', ['+x', '${dir.path}/gh', '${dir.path}/sleep']);
  final train = File('.github/workflows/release-train.yml').readAsStringSync();
  final ask = RegExp(r'^ *raw=.*$', multiLine: true).firstMatch(train)![0]!;
  final from = train.indexOf('log=""');
  final lines = train.substring(from, train.indexOf('done < <(jq', from)).replaceAll('report.md', '"\$REPORT"');
  final r = Process.runSync('bash', ['-c', 'set -euo pipefail\njob_id=7\n$ask\n$lines'], environment: {
    'PATH': '${dir.path}:${Platform.environment['PATH']}',
    'GITHUB_REPOSITORY': 'o/r',
    'REPORT': '${dir.path}/report.md',
  });
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return File('${dir.path}/report.md').readAsStringSync();
}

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

/// Runs the issue script with the text [body] while the issues [open] exist and
/// the one it finds reads [view]; answers what it sent.
({int code, String sent}) _report(String title,
    {String? end, String open = '[]', String body = 'new', String view = '{"body": "", "comments": []}'}) {
  final dir = Directory.systemTemp.createTempSync('one-open-issue');
  addTearDown(() => dir.deleteSync(recursive: true));
  File('${dir.path}/gh').writeAsStringSync(r'''
#!/usr/bin/env bash
case "$2" in
  list) cat "$FIX/open" ;;
  view) cat "$FIX/view" ;;
  *) echo "$2 $3" >> "$FIX/sent" ;;
esac
''');
  Process.runSync('chmod', ['+x', '${dir.path}/gh']);
  File('${dir.path}/open').writeAsStringSync(open);
  File('${dir.path}/view').writeAsStringSync(view);
  final text = File('${dir.path}/body.md')..writeAsStringSync(body);
  final r = Process.runSync('bash', ['scripts/ci/one_open_issue.sh', title, text.path, ?end],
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

  test('the report has the lines of the log, whether gh holds back colours or is older', () {
    const log = r"printf '2026-12-01T10:00:00.1234567Z \033[31m##[error]version code 12 was already used\033[0m\n'";
    const option = '--allow-escape-sequences';
    final newer = _leg('case "\$*" in *--help*) echo "  $option[=true|false]" ;; *$option*) $log ;; *) exit 1 ;; esac\n');
    final older = _leg('case "\$*" in *--help*) ;; *$option*) exit 1 ;; */logs*) $log ;; esac\n');
    for (final report in [newer, older]) {
      expect(report, contains('version code 12 was already used'));
      expect(report, isNot(contains('could not be read')));
    }
  });

  test('a log that could not be read is named, also beside the notes of the job', () {
    expect(_leg('exit 1\n'), contains('The log could not be read'));
    final noted = _leg('case "\$*" in */annotations*) echo "failure: the upload was refused" ;; *) exit 1 ;; esac\n');
    expect(noted, allOf(contains('The log could not be read'), contains('failure: the upload was refused')));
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

  test('the same text again is not written twice, whatever run it comes from', () {
    String text(String cause, int run) => '$cause\n\n_[run](https://github.com/o/r/actions/runs/$run)_\n';
    String view(String body, List<String> comments) => jsonEncode({
          'body': body,
          'comments': [for (final c in comments) {'body': c}],
        });
    String sent(String view) =>
        _report(_apple, open: '[{"number": 9, "title": "$_apple"}]', body: text('drift A', 3), view: view).sent;

    expect(sent(view(text('drift A', 1), [])), isEmpty, reason: 'the issue itself says it');
    expect(sent(view(text('drift B', 1), [text('drift A', 2).replaceAll('\n', '\r\n')])), isEmpty,
        reason: 'the latest comment says it');
    expect(sent(view(text('drift B', 1), [])), 'comment 9', reason: 'the cause changed');
    expect(sent(view(text('drift B', 1), [text('drift A', 1), text('drift C', 2)])), 'comment 9',
        reason: 'an older comment is not the current state');
    expect(sent('<html>'), 'comment 9', reason: 'an issue that could not be read must not swallow the report');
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
