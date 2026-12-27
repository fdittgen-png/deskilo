// SPDX-License-Identifier: AGPL-3.0-or-later
//
// scripts/grants_check.sh: the list of the read and write rights is compared
// with what a replayed database answers, and a database that does not answer
// is never taken for one without rights. The database is a stub here.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Runs the script in a folder of its own whose committed list holds
/// [committed], against a database that answers [answered].
ProcessResult _check(List<String> committed, List<String> answered) {
  final dir = Directory.systemTemp.createTempSync('grants_check');
  addTearDown(() => dir.deleteSync(recursive: true));
  Directory('${dir.path}/assets/instance').createSync(recursive: true);
  File('${dir.path}/assets/instance/grants.txt').writeAsStringSync(
    ['# the header', ...committed, ''].join('\n'),
  );
  File('${dir.path}/answer').writeAsStringSync(
    [for (final line in answered) '$line\n'].join(),
  );
  final psql = File('${dir.path}/psql')
    ..writeAsStringSync('#!/bin/sh\ncat "${dir.path}/answer"\n');
  Process.runSync('chmod', ['+x', psql.path]);
  return Process.runSync(
    'bash',
    [File('scripts/grants_check.sh').absolute.path, 'postgres://stub'],
    workingDirectory: dir.path,
    environment: {'PSQL_BIN': psql.path},
  );
}

void main() {
  const a = 'rooms authenticated select';
  const b = 'rooms.name anon select';

  test('the same rights: green, with their number', () {
    final r = _check([a, b], [a, b]);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    expect(r.stdout, contains('grants: 2 match'));
  });

  test('a right the list lacks and one it has too many: red, both shown', () {
    final r = _check([a], [b]);
    expect(r.exitCode, 1);
    expect(r.stdout, contains('-$a'));
    expect(r.stdout, contains('+$b'));
    expect(r.stdout, contains('assets/instance/grants.txt is not what'));
  });

  test('a database that names no right is red, also against an empty list', () {
    expect(_check([a], []).exitCode, 1);
    expect(_check([], []).exitCode, 1);
  });
}
