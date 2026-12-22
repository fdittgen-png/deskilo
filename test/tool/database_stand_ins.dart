// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Runs a shell script of the database jobs without a database: psql and flock
// (and what a test adds) are small programs in a folder of the test, put in
// front of the real ones, and every call of them is written down.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The address a local stack gives its database.
const localUrl = 'postgresql://postgres:postgres@127.0.0.1:54322/postgres';

/// What a script did: its exit code, all it printed, and its calls of the
/// stand-ins in order, each as the name and the arguments on one line.
class StandInRun {
  StandInRun(this.exitCode, this.output, this.calls);

  final int exitCode;
  final String output;
  final List<String> calls;

  /// The place of the first call that contains [part], or -1.
  int indexOf(String part) => calls.indexWhere((c) => c.contains(part));

  /// The place of the last call that contains [part], or -1.
  int lastIndexOf(String part) => calls.lastIndexWhere((c) => c.contains(part));
}

/// Answers what the scripts ask and refuses a statement that contains $REFUSE.
const _psql = r'''
if [ -n "$REFUSE" ]; then case "$*" in *"$REFUSE"*) exit 1 ;; esac; fi
case "$*" in *'count(*) from pg_extension'*) echo 0 ;; *pg_get_userbyid*) echo postgres ;; esac''';

/// macOS has no flock: the same lock, taken on the caller's open file.
const _flock = r'''
exec python3 -c 'import fcntl, sys
try: fcntl.flock(int(sys.argv[2]), fcntl.LOCK_EX | fcntl.LOCK_NB)
except OSError: sys.exit(1)' "$@"''';

/// Runs bash with [command] in [workingDirectory]; [programs] adds stand-ins or
/// replaces one by name with another body, and psql fails on a statement that
/// contains [refuse].
Future<StandInRun> runWithStandIns(
  List<String> command, {
  Map<String, String> programs = const {},
  Map<String, String> environment = const {},
  String refuse = '',
  String? workingDirectory,
}) async {
  final dir = Directory.systemTemp.createTempSync('stand_ins_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final log = File('${dir.path}/calls')..createSync();
  final bodies = {'psql': _psql, 'flock': _flock, ...programs};
  for (final MapEntry(key: name, value: body) in bodies.entries) {
    // The lock is asked for many times while a script waits: not worth a line.
    final note = name == 'flock'
        ? ''
        : 'echo "$name \$*" | tr "\\n" " " >> "${log.path}"; echo >> "${log.path}"\n';
    File('${dir.path}/$name').writeAsStringSync('#!/bin/bash\n$note$body\n');
    Process.runSync('chmod', ['755', '${dir.path}/$name']);
  }
  final r = await Process.run(
    'bash',
    command,
    workingDirectory: workingDirectory,
    environment: {
      'PATH': '${dir.path}:${Platform.environment['PATH']}',
      'REFUSE': refuse,
      ...environment,
    },
  );
  return StandInRun(r.exitCode, '${r.stdout}${r.stderr}', [
    for (final l in log.readAsLinesSync())
      if (l.trim().isNotEmpty) l.trim(),
  ]);
}
