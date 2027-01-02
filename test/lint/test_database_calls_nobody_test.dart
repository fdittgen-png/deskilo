// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5925: a database that is made for a test or a walk calls no server of
// anybody. The migrations leave the address of the functions of the reference
// installation in push_config. Whoever replays them for a test runs
// scripts/calls_nobody.sql directly after, and this test names a place that
// does not.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

const _step = 'calls_nobody.sql';

/// The ways a database is made from the migrations, one for each tool that
/// does it here: the CLI from a shell or from a list of words, a loop over the
/// files, psql fed with them, the installer of the app, the database of a lane.
final _replays = [
  RegExp(r'\bsupabase\s+(start|db\s+(start|reset))\b'),
  RegExp(r'''\[\s*['"](start|db)['"]\s*,\s*['"](--workdir|start|reset)['"]'''),
  RegExp(r'\bfor\s+\w+\s+in\s[^;|]*supabase/migrations/[^;|]*(;\s*do\b|\.sql\s*$)'),
  RegExp(r'supabase/migrations/[^|]*\|[^|]*\bpsql\b|\bpsql\b.*supabase/migrations/'),
  RegExp(r'\.installSchema\('),
  RegExp(r'''\bnode\(\s*['"]build['"]'''),
];

/// Files that go through the migrations and make no database that could call.
const _others = {
  'tool/instance.dart': 'makes a real server and sets its own address',
  'tool/instance_lifecycle_check.dart': 'installs as on a real server and checks the address the installer sets',
  'tool/migration_predict.sh': 'writes one transaction that is rolled back',
  'tool/function_snapshot_predict.sh': 'writes one transaction that is rolled back',
};

/// The lines of [body] without those that are only a comment.
Iterable<String> _code(String body) =>
    body.split('\n').where((l) => !RegExp(r'^\s*(#|//|--)').hasMatch(l));

bool _replaysMigrations(String body) =>
    _code(body).any((l) => _replays.any((r) => r.hasMatch(l)));

bool _callsNobody(String body) => _code(body).any((l) => l.contains(_step));

/// What makes a database in this project: workflows, scripts and tools, and the
/// helpers of the tests. The Dart tests themselves only attach to one.
Iterable<File> _places() sync* {
  for (final root in ['.github', 'scripts', 'tool', 'test/helpers']) {
    yield* filesWithExtension(root, '', recursive: true)
        .where((f) => RegExp(r'\.(yml|yaml|sh|py|mjs|js|dart)$').hasMatch(f.path))
        .where((f) => !f.path.contains('node_modules') && !f.path.contains('.dart_tool'));
  }
}

void main() {
  test('every place that replays the migrations takes the address out after it', () {
    final replaying = {
      for (final f in _places())
        if (_replaysMigrations(f.readAsStringSync())) f.path.replaceAll('\\', '/'),
    };
    // Known places: when one is no longer found, the patterns above went blind.
    expect(
      replaying,
      containsAll([
        '.github/actions/local-stack/action.yml',
        'scripts/recovery/runtime.py',
        'scripts/populated_upgrade_check.sh',
        'scripts/upgrade_equivalence_check.sh',
        'scripts/broken_upgrade_check.sh',
        'tool/factory/lane/db.py',
        ..._others.keys,
      ]),
    );
    expect(
      [
        for (final path in replaying.difference(_others.keys.toSet()))
          if (!_callsNobody(File(path).readAsStringSync())) path,
      ],
      isEmpty,
      reason: 'a database made by replaying the migrations calls the reference '
          'installation: run scripts/$_step on it directly after the replay',
    );
  });

  test('the shared stack gives its address out only after the step', () {
    final body = File('.github/actions/local-stack/action.yml').readAsStringSync();
    final start = body.indexOf('if supabase start ');
    final step = body.indexOf('-f scripts/$_step');
    final address = body.indexOf(r'echo "db-url=$url"');
    expect(start, isNonNegative);
    expect(step, greaterThan(start));
    expect(address, greaterThan(step));
  });

  test('the step empties the address and nothing else', () {
    expect(
      _code(File('scripts/$_step').readAsStringSync()).where((l) => l.trim().isNotEmpty),
      ['delete from public.push_config;'],
    );
  });

  test('a new job that leaves the step out is refused', () {
    for (final job in const [
      '      - run: supabase start',
      '      - run: |\n          supabase db reset --local',
      "command(CLI + ['start', '--workdir', path])",
      r'for f in supabase/migrations/*.sql; do psql "$url" -f "$f"; done',
      r'for m in "$here"/supabase/migrations/[0-9]*.sql; do apply "$m"; done',
      r'cat supabase/migrations/*.sql | psql "$url"',
      r'psql "$url" -f supabase/migrations/0001_base.sql',
      'await builder.installSchema(db, bundle);',
      "code, said = node('build', data, tree, names)",
    ]) {
      expect(_replaysMigrations(job), isTrue, reason: job);
      expect(_callsNobody(job), isFalse, reason: job);
      expect(_callsNobody('$job\n  # run scripts/$_step here'), isFalse, reason: 'a comment is no step');
      expect(_callsNobody('$job\n  psql "\$url" -f scripts/$_step'), isTrue, reason: job);
    }
    for (final other in const [
      '# `supabase start` is the replay',
      r'migrations=$(ls supabase/migrations/*.sql | wc -l)',
      'supabase status -o env',
      r'''grep -l "$name" supabase/migrations/*.sql''',
      "names = [p for p in changed if p.startswith('supabase/migrations/')]",
    ]) {
      expect(_replaysMigrations(other), isFalse, reason: other);
    }
  });
}
