// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A batch is merged only when its checks ran with the newest master in it:
// the real `tool/factory/lead/take_master.sh` over real git repositories, and
// where the autopilot calls it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

late Directory _tmp;
String get _seed => '${_tmp.path}/seed';
String get _origin => '${_tmp.path}/origin.git';

Map<String, String> get _env => {
  'HOME': _tmp.path,
  'FACTORY_ROOT': '${_tmp.path}/root',
  'TMPDIR': _tmp.path,
  'AM_WAIT': '0',
  for (final who in ['AUTHOR', 'COMMITTER']) ...{
    'GIT_${who}_NAME': 'ci',
    'GIT_${who}_EMAIL': 'ci@example.invalid',
  },
};

String _git(List<String> args, {String? at}) {
  final r = Process.runSync('git', ['-C', at ?? _seed, ...args], environment: _env);
  if (r.exitCode != 0) throw StateError('git $args: ${r.stderr}');
  return '${r.stdout}'.trim();
}

/// Writes [path] on [branch] and pushes it, as another session would.
void _land(String branch, String path, String text) {
  _git(['fetch', '-q', 'origin']);
  _git(['checkout', '-q', '-B', branch, 'origin/$branch']);
  File('$_seed/$path').writeAsStringSync(text);
  _git(['add', path]);
  _git(['commit', '-q', '-m', 'write $path']);
  _git(['push', '-q', 'origin', branch]);
}

String _tip(String branch) => _git(['rev-parse', 'refs/heads/$branch'], at: _origin);

bool _holds(String branch, String other) =>
    Process.runSync('git', [
      '-C',
      _origin,
      'merge-base',
      '--is-ancestor',
      other,
      branch,
    ], environment: _env).exitCode ==
    0;

({int code, String out}) _take() {
  final r = Process.runSync('bash', [
    '${Directory.current.path}/tool/factory/lead/take_master.sh',
    '1',
  ], environment: _env);
  return (code: r.exitCode, out: '${r.stdout}${r.stderr}');
}

void main() {
  setUp(() {
    _tmp = Directory.systemTemp.createTempSync('take_master_');
    _git(['init', '-q', '--bare', _origin], at: _tmp.path);
    _git(['init', '-q', '-b', 'master', _seed], at: _tmp.path);
    _git(['remote', 'add', 'origin', _origin]);
    File('$_seed/a.txt').writeAsStringSync('base\n');
    _git(['add', 'a.txt']);
    _git(['commit', '-q', '-m', 'base']);
    _git(['branch', 'int/v3-r1']);
    _git(['push', '-q', 'origin', 'master', 'int/v3-r1']);
    _land('int/v3-r1', 'one.txt', 'an item of batch 1\n');
    _git(['push', '-q', 'origin', 'int/v3-r1:refs/heads/int/v3-r2']);
    _land('int/v3-r2', 'two.txt', 'an item of batch 2\n');
    _git(['clone', '-q', _origin, '${_tmp.path}/root'], at: _tmp.path);
  });
  tearDown(() => _tmp.deleteSync(recursive: true));

  test('a batch that holds the newest master may be merged, and nothing is written', () {
    final before = [_tip('int/v3-r1'), _tip('int/v3-r2')];
    final r = _take();
    expect(r.code, 0, reason: r.out);
    expect(r.out, isEmpty);
    expect([_tip('int/v3-r1'), _tip('int/v3-r2')], before);
  });

  test('master moved: the batch takes it in, the next batch takes the batch in, and the checks run again', () {
    _land('master', 'other.txt', 'another change\n');
    final green = _tip('int/v3-r1');
    final r = _take();
    expect(r.code, 10, reason: r.out);
    expect(_holds('int/v3-r1', 'master'), isTrue);
    // The pull request follows by a fast-forward, so its head is never rewritten.
    expect(_holds('int/v3-r1', green), isTrue);
    expect(_holds('int/v3-r2', 'int/v3-r1'), isTrue);
    expect(_git(['show', 'int/v3-r2:two.txt'], at: _origin), 'an item of batch 2');
    expect(_take().code, 0);
  });

  test('a conflict with master changes no branch and names the file', () {
    _land('master', 'one.txt', 'the same file, otherwise\n');
    final before = [_tip('int/v3-r1'), _tip('int/v3-r2')];
    final r = _take();
    expect(r.code, 1, reason: r.out);
    expect(r.out, contains('one.txt'));
    expect([_tip('int/v3-r1'), _tip('int/v3-r2')], before);
    expect(_git(['worktree', 'list'], at: '${_tmp.path}/root').split('\n'), hasLength(1));
  });

  test('the last batch has no next one to write to', () {
    _git(['push', '-q', 'origin', '--delete', 'int/v3-r2']);
    _git(['fetch', '-q', '--prune', 'origin'], at: '${_tmp.path}/root');
    _land('master', 'other.txt', 'another change\n');
    expect(_take().code, 10);
    expect(_holds('int/v3-r1', 'master'), isTrue);
  });

  test('the autopilot asks for the newest master before its one merge', () {
    final pilot = File('tool/factory/lead/autopilot.sh').readAsStringSync();
    expect('gh pr merge'.allMatches(pilot), hasLength(1));
    final asks = pilot.indexOf('take_master.sh');
    expect(asks, greaterThan(0));
    expect(asks, lessThan(pilot.indexOf('gh pr merge')));
  });
}
