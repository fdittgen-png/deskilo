// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A test that is green until a certain day stops everybody on that day, so the
// nightly run believes it is two weeks later (scripts/tests_day.sh). Run here
// with stand-ins for date, sudo, the compiler and the test command, these pin:
// without a day the tests run as ever, the app's tests never touch the clock of
// the machine, the clock is right again after the database tests whatever they
// answered, and the nightly is the run that lives ahead.
import 'dart:io';

import 'package:deskilo/core/time/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import 'database_stand_ins.dart';

/// The right time of the stand-in machine, in seconds since 1970, and the time
/// of the day it is asked for: 14 days and 100 seconds later.
const _now = 1000000, _asked = _now + 14 * 86400 + 100;

/// GNU date as the script uses it: today, the day asked for, or a day in words.
const _date = '''
case "\$*" in
  *' @'*) echo '8 January 2027, 23:20 UTC' ;;
  *' -d '*) echo $_asked ;;
  *) echo $_now ;;
esac''';

/// Runs the script with [words] on [day]; the command under test is a stand-in
/// named `checks` that takes 40 seconds and answers [answer].
Future<StandInRun> _onDay(String day, List<String> words, {int answer = 0}) {
  final dir = Directory.systemTemp.createTempSync('uptime_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final uptime = File('${dir.path}/uptime')..writeAsStringSync('500.25 900.00\n');
  return runWithStandIns(
    ['scripts/tests_day.sh', ...words],
    programs: {
      'date': _date,
      'sudo': '',
      'cc': '',
      'flutter': r'echo "$TESTS_CLOCK_AHEAD seconds ahead by ${LD_PRELOAD##*/}"',
      'checks': 'echo "540.75 990.00" > "${uptime.path}"; exit $answer',
    },
    environment: {'TESTS_DAY': day, 'UPTIME_FILE': uptime.path},
  );
}

YamlMap _workflow(String name) =>
    loadYaml(File('.github/workflows/$name.yml').readAsStringSync()) as YamlMap;

YamlMap _step(YamlMap workflow, String job, String name) =>
    (((workflow['jobs'] as YamlMap)[job] as YamlMap)['steps'] as YamlList)
        .cast<YamlMap>()
        .singleWhere((s) => s['name'] == name);

void main() {
  test('without a day the tests run as ever', () async {
    final app = await _onDay('', ['app', 'flutter', 'test', '--concurrency', '3', 'a_test.dart']);
    expect(app.exitCode, 0, reason: app.output);
    expect(app.calls, ['flutter test --concurrency 3 a_test.dart']);

    final database = await _onDay('', ['machine', 'checks', 'all'], answer: 1);
    expect(database.exitCode, 1);
    expect(database.calls, ['checks all']);
  });

  test("the app's tests believe in the day, the machine keeps its own", () async {
    final run = await _onDay('+14 days 23:20', ['app', 'flutter', 'test', 'a_test.dart']);
    expect(run.exitCode, 0, reason: run.output);
    expect(run.calls.last, 'flutter test a_test.dart');
    expect(run.output, contains('${_asked - _now} seconds ahead by tests_clock.so'));
    expect(run.indexOf('sudo '), -1);
    expect(run.output, contains('the tests believe it is 8 January 2027'));
  });

  test('the clock of the app believes in the day its run was asked for', () {
    final dir = Directory.systemTemp.createTempSync('day_');
    addTearDown(() => dir.deleteSync(recursive: true));
    // The file system keeps the time of the machine.
    final machine = (File('${dir.path}/now')..writeAsStringSync('')).lastModifiedSync();
    final ahead = int.parse(Platform.environment['TESTS_CLOCK_AHEAD'] ?? '0');
    expect(const SystemClock().now().difference(machine).inSeconds, closeTo(ahead, 5));
  });

  test('the machine has the right time again, whatever its tests answered', () async {
    for (final answer in const [0, 3]) {
      final run = await _onDay('+14 days 23:20', ['machine', 'checks', 'all'], answer: answer);
      expect(run.exitCode, answer, reason: run.output);
      final checks = run.indexOf('checks all');
      expect(run.indexOf('sudo date -u -s @$_asked'), inExclusiveRange(-1, checks));
      // 40 seconds went by on the counter that no clock changes.
      expect(run.calls.last, 'sudo date -u -s @${_now + 40}', reason: 'after the answer $answer');
    }
  });

  test('a word nobody knows is refused before anything runs', () async {
    final run = await _onDay('+14 days', ['database']);
    expect(run.exitCode, 2);
    expect(run.calls, isEmpty);
  });

  test('the nightly is two weeks ahead, every other run believes in today unless asked', () {
    final quality = _workflow('quality');
    expect(
      (quality['env'] as YamlMap)['TESTS_DAY'],
      "\${{ github.event_name == 'schedule' && '+14 days 23:20' || inputs.day || '' }}",
    );
    expect(
      File('scripts/test_shard_run.sh').readAsStringSync(),
      contains("FLUTTER_TEST='bash scripts/tests_day.sh app flutter test'"),
    );
  });

  test('the database is tested on that day as well as today, and a red day is a red job', () {
    final quality = _workflow('quality');
    final today = _step(quality, 'database', 'Database disciplines');
    expect('${today['run']}', isNot(contains('tests_day.sh')));
    final ahead = _step(quality, 'database', 'Database disciplines on another day');
    expect('${ahead['run']}'.trim().split('\n'), [
      r'[ -n "$TESTS_DAY" ] || { echo "no other day is asked for"; exit 0; }',
      r'bash scripts/tests_day.sh machine bash scripts/pgtap_run.sh "$DB_URL"',
    ]);
    expect(
      '${_step(quality, 'database', 'Gate')['run']}',
      contains(r'"Database disciplines on another day=${{ steps.pgtap_day.outcome }}"'),
    );
  });

  test('a preview can be asked for any day', () {
    for (final (name, job, step, script) in const [
      ('db-preview', 'preview', 'Database disciplines', 'scripts/tests_day.sh machine '),
      ('lint-preview', 'tests', 'The tests', 'scripts/test_shard_run.sh '),
    ]) {
      final preview = _workflow(name);
      final on = (preview['on'] ?? preview[true]) as YamlMap;
      final inputs = (on['workflow_dispatch'] as YamlMap)['inputs'] as YamlMap;
      expect((inputs['day'] as YamlMap)['default'], '', reason: name);
      final tests = _step(preview, job, step);
      expect((tests['env'] as YamlMap)['TESTS_DAY'], r'${{ inputs.day }}', reason: name);
      expect('${tests['run']}', contains(script), reason: name);
    }
  });
}
