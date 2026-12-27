// SPDX-License-Identifier: AGPL-3.0-or-later
//
// scripts/races_run.sh runs the scripts that need two real sessions, side by
// side on copies of the database. The first test pins that none is missing from
// its list; the others run it over harmless scripts of the same names and pin
// that a red one is named, fails the run, and reaches the right row of the
// quality report. The check of sizes takes minutes: it runs in the night, or
// when somebody names it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'database_stand_ins.dart';

/// The scripts the runner lists, by path.
List<String> _listed() => [
  for (final m in RegExp(
    r'^scripts/[a-z_]+\.sh$',
    multiLine: true,
  ).allMatches(File('scripts/races_run.sh').readAsStringSync()))
    m[0]!,
];

/// The script that only the nightly run starts by itself.
const _nightly = 'scripts/take_on_volume_check.sh';

/// Runs the runner with [names] in a folder where every script only says which
/// database it was given; the one called [red] fails. [event] is what started
/// the run on GitHub. `order` names the scripts as they started and ended.
Future<({StandInRun run, String outputs, List<String> order})> _races({
  List<String> names = const [],
  String red = '',
  String event = 'push',
}) async {
  final tree = Directory.systemTemp.createTempSync('races_');
  addTearDown(() => tree.deleteSync(recursive: true));
  Directory('${tree.path}/scripts/lib').createSync(recursive: true);
  for (final f in ['races_run.sh', 'lib/db_copies.sh']) {
    File('scripts/$f').copySync('${tree.path}/scripts/$f');
  }
  for (final f in [..._listed(), _nightly]) {
    File('${tree.path}/$f').writeAsStringSync(
      'echo "start $f" >> order; trap \'echo "end $f" >> order\' EXIT; '
      'echo "on \$1"; echo "${f.endsWith('/$red') ? 'both sessions won' : 'one won'}"; '
      'exit ${f.endsWith('/$red') ? 1 : 0}\n',
    );
  }
  final outputs = File('${tree.path}/outputs')..createSync();
  final run = await runWithStandIns(
    ['scripts/races_run.sh', localUrl, ...names],
    environment: {'GITHUB_OUTPUT': outputs.path, 'GITHUB_EVENT_NAME': event},
    workingDirectory: tree.path,
  );
  final order = File('${tree.path}/order');
  return (
    run: run,
    outputs: outputs.readAsStringSync(),
    order: order.existsSync() ? order.readAsLinesSync() : const <String>[],
  );
}

void main() {
  test('every script with two sessions is in the list, once', () {
    final listed = _listed();
    expect(listed.toSet(), hasLength(listed.length));
    final twoSessions = RegExp(r'(_race|race_check|concurrency_check)\.sh$');
    expect(
      listed,
      containsAll([
        for (final f in Directory('scripts').listSync())
          if (twoSessions.hasMatch(f.path)) f.path,
      ]),
      reason: 'name it in scripts/races_run.sh, or no run ever starts it',
    );
    for (final f in listed) {
      expect(File(f).existsSync(), isTrue, reason: '$f is listed but missing');
    }
  });

  test(
    'all run, each on a copy, and every row of the report is green',
    () async {
      final (:run, :outputs, order: _) = await _races();
      expect(run.exitCode, 0, reason: run.output);
      for (final f in _listed()) {
        expect(run.output, contains('::group::${f.split('/').last}: success'));
      }
      expect(
        RegExp(
          r'^on .*/test_copy_[1-6]$',
          multiLine: true,
        ).allMatches(run.output),
        hasLength(_listed().length),
      );
      expect(
        outputs,
        'concurrency=success\nflags=success\nmcp=success\nposted=success\n',
      );
      expect(
        run.lastIndexOf('drop database if exists test_copy_6 '),
        isNot(-1),
      );
    },
  );

  test('a red script fails the run, is named with its last words, and turns its own row red', () async {
    for (final (script, rows) in [
      (
        'feature_flags_race.sh',
        'concurrency=success\nflags=failure\nmcp=success\nposted=success\n',
      ),
      (
        'db_race_check.sh',
        'concurrency=success\nflags=success\nmcp=failure\nposted=success\n',
      ),
      (
        'till_last_lot_race.sh',
        'concurrency=failure\nflags=success\nmcp=success\nposted=success\n',
      ),
      (
        'billing_run_race.sh',
        'concurrency=failure\nflags=success\nmcp=success\nposted=success\n',
      ),
      (
        'posted_documents_check.sh',
        'concurrency=success\nflags=success\nmcp=success\nposted=failure\n',
      ),
    ]) {
      final (:run, :outputs, order: _) = await _races(red: script);
      expect(run.exitCode, 1, reason: script);
      final end = run.output.substring(run.output.lastIndexOf('::error::'));
      expect(end, startsWith('::error::$script failed:'));
      expect(end, contains('both sessions won'));
      expect(outputs, rows);
    }
  });

  test('the check of sizes runs in the night, or when it is named', () async {
    expect(File(_nightly).existsSync(), isTrue);
    final said = '::group::${_nightly.split('/').last}: success';
    final (run: byDay, outputs: _, order: _) = await _races();
    expect(byDay.output, isNot(contains(said)));
    final (run: byNight, :outputs, :order) = await _races(event: 'schedule');
    expect(byNight.exitCode, 0, reason: byNight.output);
    expect(byNight.output, contains(said));
    expect(
      '::group::'.allMatches(byNight.output),
      hasLength(_listed().length + 1),
    );
    expect(outputs, startsWith('concurrency=success\n'));
    // it measures how long a call takes, and another script at work would be in the measure
    expect(order.sublist(order.length - 2), [
      'start $_nightly',
      'end $_nightly',
    ]);
    final (run: named, outputs: _, order: _) = await _races(
      names: [_nightly.split('/').last],
    );
    expect(named.output, contains(said));
  });

  test('named scripts run alone and say nothing for the report', () async {
    final (:run, :outputs, order: _) = await _races(
      names: ['stock_transfer_race.sh'],
    );
    expect(run.exitCode, 0, reason: run.output);
    expect('::group::'.allMatches(run.output), hasLength(1));
    expect(outputs, isEmpty);
  });

  test('a name that is no script is refused before anything runs', () async {
    for (final name in ['no_such_race.sh', '../x.sh']) {
      final (:run, outputs: _, order: _) = await _races(names: [name]);
      expect(run.exitCode, 1, reason: name);
      expect(run.calls, isEmpty);
    }
  });
}
