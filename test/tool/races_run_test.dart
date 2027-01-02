// SPDX-License-Identifier: AGPL-3.0-or-later
//
// scripts/races_run.sh runs the scripts that need two real sessions, side by
// side on copies of the database. The first test pins that none is missing from
// its list; the others run it over harmless scripts of the same names and pin
// that a red one is named, fails the run, and reaches the right row of the
// quality report. The check of sizes and the upgrade that breaks take minutes:
// they run in the night, or when somebody names them.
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

/// The scripts that only the nightly run starts by itself, in their order.
const _nightly = [
  'scripts/take_on_volume_check.sh',
  'scripts/broken_upgrade_check.sh',
  'scripts/upgrade_equivalence_check.sh',
];

/// Runs the runner with [names] in a folder where every script only says which
/// database it was given; the one called [red] fails. [event] is what started
/// the run on GitHub. Those in [two] work on two databases, and a script fails
/// when another holds its database. `order` names the scripts as they started
/// and ended.
Future<({StandInRun run, String outputs, List<String> order})> _races({
  List<String> names = const [],
  String red = '',
  String event = 'push',
  List<String> two = const ['business_exchange_check.sh'],
  int jobs = 6,
}) async {
  final tree = Directory.systemTemp.createTempSync('races_');
  addTearDown(() => tree.deleteSync(recursive: true));
  Directory('${tree.path}/scripts/lib').createSync(recursive: true);
  for (final f in ['races_run.sh', 'lib/db_copies.sh']) {
    File('scripts/$f').copySync('${tree.path}/scripts/$f');
  }
  final runner = File('${tree.path}/scripts/races_run.sh');
  runner.writeAsStringSync(
    runner.readAsStringSync().replaceFirst(
      RegExp(r"^TWO='.*'$", multiLine: true),
      "TWO='${two.map((f) => 'scripts/$f').join(' ')}'",
    ),
  );
  for (final f in [..._listed(), ..._nightly]) {
    File('${tree.path}/$f').writeAsStringSync(
      'echo "start $f" >> order; trap \'echo "end $f" >> order\' EXIT; '
      'for d in "\$@"; do mkdir "in_use_\${d##*/}" || exit 9; done; '
      '${two.length > 1 ? 'sleep .1; ' : ''}for d in "\$@"; do rmdir "in_use_\${d##*/}"; done; '
      'echo "on \$1"; echo "with \${2:-none}"; echo "${f.endsWith('/$red') ? 'both sessions won' : 'one won'}"; '
      'exit ${f.endsWith('/$red') ? 1 : 0}\n',
    );
  }
  final outputs = File('${tree.path}/outputs')..createSync();
  final run = await runWithStandIns(
    ['scripts/races_run.sh', localUrl, ...names],
    environment: {
      'GITHUB_OUTPUT': outputs.path,
      'GITHUB_EVENT_NAME': event,
      'RACE_JOBS': '$jobs',
    },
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

  test('what measures its time runs in the night, or when it is named', () async {
    String said(String f) => '::group::${f.split('/').last}: success';
    final (run: byDay, outputs: _, order: _) = await _races();
    final (run: byNight, :outputs, :order) = await _races(event: 'schedule');
    expect(byNight.exitCode, 0, reason: byNight.output);
    for (final f in _nightly) {
      expect(File(f).existsSync(), isTrue, reason: f);
      expect(byDay.output, isNot(contains(said(f))));
      expect(byNight.output, contains(said(f)));
    }
    expect(
      '::group::'.allMatches(byNight.output),
      hasLength(_listed().length + _nightly.length),
    );
    expect(outputs, startsWith('concurrency=success\n'));
    // they measure how long something takes, and another script at work would be in the measure
    expect(order.sublist(order.length - 2 * _nightly.length), [
      for (final f in _nightly) ...['start $f', 'end $f'],
    ]);
    for (final f in _nightly) {
      final (run: named, outputs: _, order: _) = await _races(
        names: [f.split('/').last],
      );
      expect(named.output, contains(said(f)));
    }
  });

  test('named scripts run alone and say nothing for the report', () async {
    final (:run, :outputs, order: _) = await _races(
      names: ['stock_transfer_race.sh'],
    );
    expect(run.exitCode, 0, reason: run.output);
    expect('::group::'.allMatches(run.output), hasLength(1));
    expect(outputs, isEmpty);
  });

  test('a script with two databases gets two copies, also when it is alone', () async {
    final (:run, outputs: _, order: _) = await _races(
      names: ['business_exchange_check.sh'],
    );
    expect(run.exitCode, 0, reason: run.output);
    expect(run.output, contains('/test_copy_1\nwith '));
    expect(run.output, matches(RegExp(r'^with .*/test_copy_2$', multiLine: true)));
    final (run: other, outputs: _, order: _) = await _races(
      names: ['stock_transfer_race.sh'],
    );
    expect(other.output, contains('with none'));
  });

  test('scripts that each need two copies never wait for each other for ever', () async {
    final two = [
      for (final f in _listed().take(12)) f.split('/').last,
    ];
    final (:run, outputs: _, order: _) = await _races(
      names: [
        ...two,
        for (final f in _listed().skip(12).take(6)) f.split('/').last,
      ],
      two: two,
      jobs: 4,
    );
    expect(run.exitCode, 0, reason: run.output);
    expect(
      RegExp(r'^with .*/test_copy_[1-4]$', multiLine: true).allMatches(run.output),
      hasLength(two.length),
    );
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('a name that is no script is refused before anything runs', () async {
    for (final name in ['no_such_race.sh', '../x.sh']) {
      final (:run, outputs: _, order: _) = await _races(names: [name]);
      expect(run.exitCode, 1, reason: name);
      expect(run.calls, isEmpty);
    }
  });
}
