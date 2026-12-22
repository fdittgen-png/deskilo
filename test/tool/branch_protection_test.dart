// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The checker of the rules for master, driven as the real script against a
// stub API. Three facts, three results (#1446): verified-match (0),
// verified-drift (1), unverified-access (2). An answer nobody could read must
// never pass for a verdict, and nothing may be written from one. No test
// touches a setting: the stub records what would have been sent.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The stub client: answers an "api PATH" call from the files in FIX, and
/// records the body and path of a write instead of sending it.
const _stubGh = r'''
#!/usr/bin/env bash
shift                       # "api"
if [ "$1" = "-X" ]; then
  printf '%s' "$3" > "$FIX/$2.path"; cat > "$FIX/$2.body"; echo '{"id": 7}'; exit 0
fi
case "$1" in
  */rules/branches/master\?*) key=rules ;;
  */rulesets\?*)              key=rulesets ;;
  */rulesets/*)               echo "{\"id\": ${1##*/}}"; exit 0 ;;
  *)                          echo "stub: unexpected $1" >&2; exit 1 ;;
esac
[ ! -f "$FIX/$key.json" ] || { cat "$FIX/$key.json"; exit 0; }
[ ! -f "$FIX/$key.err" ] || { cat "$FIX/$key.err" >&2; exit 1; }
echo "stub: no answer for $key" >&2; exit 1
''';

const _file = 'docs/ci/master-ruleset.json';
const _denied = 'gh: Resource not accessible by integration (HTTP 403)';

late Directory _dir;

/// The committed rules, as the API answers them once they are in force.
List<Map<String, dynamic>> _committed() => [
      for (final rule in (jsonDecode(File(_file).readAsStringSync())
          as Map<String, dynamic>)['rules'] as List)
        rule as Map<String, dynamic>,
    ];

/// The parameters of the committed rule of [type] within [rules].
Map<String, dynamic> _parameters(List<Map<String, dynamic>> rules, String type) =>
    rules.singleWhere((r) => r['type'] == type)['parameters'] as Map<String, dynamic>;

/// Writes the fixture [files] (name to content) and runs the real script.
({int code, String out}) run(List<String> args, {Map<String, String> files = const {}}) {
  files.forEach((name, body) => File('${_dir.path}/$name').writeAsStringSync(body));
  final r = Process.runSync('bash', ['scripts/branch_protection.sh', ...args],
      environment: {'GH': '${_dir.path}/gh', 'FIX': _dir.path});
  return (code: r.exitCode, out: '${r.stdout}${r.stderr}');
}

/// Whether the script sent a write with [method].
bool _wrote(String method) => File('${_dir.path}/$method.body').existsSync();

void main() {
  setUp(() {
    _dir = Directory.systemTemp.createTempSync('branch-protection');
    File('${_dir.path}/gh').writeAsStringSync(_stubGh);
    Process.runSync('chmod', ['+x', '${_dir.path}/gh']);
  });
  tearDown(() => _dir.deleteSync(recursive: true));

  group('verify', () {
    test('a branch without any rule is drift, and every rule is named', () {
      final r = run(['verify'], files: {'rules.json': '[]'});
      expect(r.code, 1, reason: r.out);
      expect(r.out, contains('result=verified-drift'));
      for (final rule in _committed()) {
        expect(r.out, contains('rule not enforced: ${rule['type']}'));
      }
    });

    test('the committed rules in force are a match', () {
      final r = run(['verify'], files: {'rules.json': jsonEncode(_committed())});
      expect(r.code, 0, reason: r.out);
      expect(r.out, contains('result=verified-match'));
    });

    test('one missing required check is drift that names it, and only it', () {
      final rules = _committed();
      (_parameters(rules, 'required_status_checks')['required_status_checks'] as List)
          .removeWhere((c) => (c as Map)['context'] == 'quality · database');
      final r = run(['verify'], files: {'rules.json': jsonEncode(rules)});
      expect(r.code, 1, reason: r.out);
      expect(r.out, contains('required check MISSING: quality · database'));
      expect('MISSING'.allMatches(r.out), hasLength(1));
    });

    test('strict mode switched on is drift; stronger or further rules are not', () {
      final strict = _committed();
      _parameters(strict, 'required_status_checks')['strict_required_status_checks_policy'] = true;
      final drift = run(['verify'], files: {'rules.json': jsonEncode(strict)});
      expect(drift.code, 1, reason: drift.out);
      expect(drift.out, contains('strict_required_status_checks_policy is not false'));

      final more = _committed();
      _parameters(more, 'pull_request')
        ..['required_approving_review_count'] = 1
        ..['require_code_owner_review'] = true;
      (_parameters(more, 'required_status_checks')['required_status_checks'] as List)
          .add({'context': 'legal · licence', 'integration_id': 15368});
      more.add({'type': 'required_linear_history'});
      final match = run(['verify'], files: {'rules.json': jsonEncode(more)});
      expect(match.code, 0, reason: match.out);
    });

    test('a 403, no answer and an answer that is no list are unverified, never drift', () {
      for (final files in [
        {'rules.err': _denied},
        {'rules.err': 'error connecting to api.github.com: dial tcp: no host'},
        {'rules.json': '<html><body>502 Bad Gateway</body></html>'},
        {'rules.json': ''},
        {'rules.json': '{"message": "ok"}'},
      ]) {
        for (final f in ['rules.json', 'rules.err']) {
          final old = File('${_dir.path}/$f');
          if (old.existsSync()) old.deleteSync();
        }
        final r = run(['verify'], files: files);
        expect(r.code, 2, reason: '$files\n${r.out}');
        expect(r.out, contains('result=unverified-access'));
        expect(r.out, isNot(contains('verified-drift')));
        expect(r.out, isNot(contains('not enforced')));
      }
    });
  });

  test('show tells a branch without rules from one it could not read', () {
    final none = run(['show'], files: {'rules.json': '[]'});
    expect(none.code, 0, reason: none.out);
    expect(none.out, contains('has no rule'));
    File('${_dir.path}/rules.json').deleteSync();
    final denied = run(['show'], files: {'rules.err': _denied});
    expect(denied.code, 2, reason: denied.out);
    expect(denied.out, contains('UNREADABLE'));
    expect(denied.out, isNot(contains('has no rule')));
  });

  group('apply-ruleset', () {
    test('creates the committed ruleset when none has its name', () {
      final r = run(['apply-ruleset'], files: {
        'rulesets.json': '[{"id": 3, "name": "another"}]',
        'rules.json': jsonEncode(_committed()),
      });
      expect(r.code, 0, reason: r.out);
      expect(File('${_dir.path}/POST.path').readAsStringSync(), endsWith('/rulesets'));
      expect(File('${_dir.path}/POST.body').readAsStringSync(), File(_file).readAsStringSync());
      expect(_wrote('PUT'), isFalse);
      expect(r.out, stringContainsInOrder(['Before', 'After (ruleset 7)', 'verified-match']));
    });

    test('updates the one of the same name and leaves the others alone', () {
      final r = run(['apply-ruleset'], files: {
        'rulesets.json': '[{"id": 3, "name": "another"}, {"id": 4, "name": "master"}]',
        'rules.json': jsonEncode(_committed()),
      });
      expect(r.code, 0, reason: r.out);
      expect(File('${_dir.path}/PUT.path').readAsStringSync(), endsWith('/rulesets/4'));
      expect(_wrote('POST'), isFalse);
      expect(r.out, stringContainsInOrder(['Before (ruleset 4)', 'After (ruleset 4)']));
    });

    test('writes nothing when it could not read, or cannot tell which one', () {
      final denied = run(['apply-ruleset'], files: {'rulesets.err': _denied});
      expect(denied.code, 2, reason: denied.out);
      final twice = run(['apply-ruleset'],
          files: {'rulesets.json': '[{"id": 3, "name": "master"}, {"id": 4, "name": "master"}]'});
      expect(twice.code, 1, reason: twice.out);
      expect(_wrote('POST') || _wrote('PUT'), isFalse);
    });
  });

  test('the classic commands are gone', () {
    for (final old in ['apply', 'apply-checks']) {
      expect(run([old]).code, 64, reason: old);
    }
  });
}
