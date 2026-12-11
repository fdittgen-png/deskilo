// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4891 -- a race script may rest a scheduled database job while it runs, but only on the local or CI stack, a
// database on this machine that is thrown away after the run. A shared database keeps its jobs: there the cases that
// would need the pause are skipped. This test holds the guard: every pause of a cron job under scripts/ lies in the
// local-host arm of a `case "$(db_host "$url")"`, and db_host names the host of every form of database URL.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _pause = 'update cron.job set active = false';
const _localArm = 'localhost | 127.0.0.1 | ::1)';

void main() {
  final scripts = Directory('scripts')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.sh'))
      .toList();

  test('every pause of a cron job lies in the local-host arm, never on a shared database', () {
    final pausing = [
      for (final f in scripts)
        if (f.readAsStringSync().contains(_pause)) f,
    ];
    expect(
      pausing,
      isNotEmpty,
      reason: 'stock_transfer_race.sh rests the hourly cycle-count job',
    );
    for (final f in pausing) {
      final text = f.readAsStringSync();
      for (final at in _allIndexes(text, _pause)) {
        final arm = text.lastIndexOf(_localArm, at);
        final guard = text.lastIndexOf('case "\$(db_host "\$url")" in', at);
        expect(
          arm,
          greaterThan(guard),
          reason:
              '${f.path}: the pause follows the local-host arm of its host check',
        );
        expect(
          guard,
          isNot(-1),
          reason: '${f.path}: the pause is inside a check of the database host',
        );
        final between = text.substring(arm, at);
        expect(
          between.contains(';;'),
          isFalse,
          reason:
              '${f.path}: no other arm begins between the local one and the pause',
        );
      }
    }
  });

  test('db_host names the host of each form of database URL; a form it cannot read is not local', () async {
    final script = File('scripts/stock_transfer_race.sh').readAsStringSync();
    final start = script.indexOf('db_host() {');
    final end = script.indexOf('\n}\n', start);
    expect(start, isNot(-1));
    final function = script.substring(start, end + 2);
    const cases = {
      'postgresql://postgres:postgres@127.0.0.1:54322/postgres': '127.0.0.1',
      'postgres://u:p@localhost/db?sslmode=disable': 'localhost',
      'postgresql://u:p@[::1]:5432/x': '::1',
      'postgresql://postgres.ref:pw@aws-0-eu-west-1.pooler.supabase.com:6543/postgres':
          'aws-0-eu-west-1.pooler.supabase.com',
      'host=127.0.0.1 port=5432': 'host=127.0.0.1 port=5432',
    };
    for (final e in cases.entries) {
      final r = await Process.run('bash', [
        '-c',
        '$function\ndb_host "\$1"',
        'db_host',
        e.key,
      ]);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      expect(r.stdout, e.value, reason: e.key);
    }
  });
}

Iterable<int> _allIndexes(String text, String needle) sync* {
  for (var i = text.indexOf(needle); i != -1; i = text.indexOf(needle, i + 1)) {
    yield i;
  }
}
