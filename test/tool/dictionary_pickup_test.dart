// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refreshed data dictionary reaches master with a batch: the real
// `tool/factory/lead/dictionary_pickup.sh` over real git repositories. It
// takes the generated files and nothing else, never goes back to an older
// schema marker, never makes a batch of its own, and a refused push leaves
// the worktree as it was.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _int = 'int/v3-r2';
const _refresh = 'ci/dictionary-refresh';
const _files = [
  'docs/database/columns.csv',
  'docs/database/dictionary.html',
  'docs/database/dictionary.json',
  'docs/database/relationships.csv',
];

late Directory _tmp;
String get _work => '${_tmp.path}/work';

String _git(List<String> args, {String? at}) {
  final r = Process.runSync('git', ['-C', at ?? _work, ...args]);
  if (r.exitCode != 0) throw StateError('git $args: ${r.stderr}');
  return '${r.stdout}'.trim();
}

void _write(String path, String text) => File('$_work/$path')
  ..createSync(recursive: true)
  ..writeAsStringSync(text);

void _dictionary(int marker) {
  for (final f in _files) {
    _write(
      f,
      f.endsWith('.json')
          ? '{\n    "meta": {\n        "schemaMarker": $marker,\n'
                '        "x": 1\n    }\n}\n'
          : 'rendered at $marker\n',
    );
  }
}

void _commit(String message) {
  _git(['add', '-A']);
  _git(['commit', '-q', '-m', message]);
}

/// Master at marker 10, a refresh at [refresh] that also carries an older
/// master's `lib/a.txt`, and the next integration branch checked out, with
/// one item on it when [item] is true.
void _repositories({required int refresh, bool item = true}) {
  _git(['init', '-q', '--bare', '${_tmp.path}/origin.git'], at: _tmp.path);
  _git(['init', '-q', '-b', 'master', _work], at: _tmp.path);
  _git(['config', 'user.email', 'ci@example.invalid']);
  _git(['config', 'user.name', 'ci']);
  _git(['config', 'commit.gpgsign', 'false']);
  _git(['remote', 'add', 'origin', '${_tmp.path}/origin.git']);
  _dictionary(10);
  _write('lib/a.txt', 'old\n');
  _commit('base');
  _git(['checkout', '-q', '-b', _refresh]);
  _dictionary(refresh);
  _git(['commit', '-q', '--allow-empty', '-a', '-m', 'refresh']);
  _git(['checkout', '-q', 'master']);
  _write('lib/a.txt', 'new\n');
  _commit('a batch');
  _git(['checkout', '-q', '-b', _int]);
  if (item) {
    _write('lib/b.txt', 'an item\n');
    _commit('an item');
  }
  _git(['push', '-q', 'origin', 'master', _refresh, _int]);
  _git(['fetch', '-q', 'origin']);
}

ProcessResult _pickup() => Process.runSync('bash', [
  '${Directory.current.path}/tool/factory/lead/dictionary_pickup.sh',
  _int,
], workingDirectory: _work);

String _onOrigin(String path) =>
    _git(['show', '$_int:$path'], at: '${_tmp.path}/origin.git');

void main() {
  setUp(() => _tmp = Directory.systemTemp.createTempSync('dictionary_pickup'));
  tearDown(() => _tmp.deleteSync(recursive: true));

  test('a newer dictionary is pushed onto the next batch, and only it', () {
    _repositories(refresh: 12);
    final before = _git(['rev-parse', 'HEAD']);
    final r = _pickup();
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    expect('${r.stdout}', contains('refreshed from 10 to 12'));
    expect(_onOrigin('docs/database/dictionary.json'), contains(': 12,'));
    expect(
      _git(['diff', '--name-only', before, 'HEAD']).split('\n'),
      _files,
      reason: 'the refresh starts from an older master',
    );
    expect(_onOrigin('lib/a.txt'), 'new');
    expect(_git(['status', '--porcelain']), isEmpty);
    final again = _pickup();
    expect(again.exitCode, 0);
    expect('${again.stdout}', contains('already at 12'));
  });

  test('an older refresh never replaces a newer dictionary', () {
    _repositories(refresh: 9);
    final r = _pickup();
    expect(r.exitCode, 0);
    expect('${r.stdout}', contains('already at 10'));
    expect(_onOrigin('docs/database/dictionary.json'), contains(': 10,'));
  });

  test('an empty batch is not opened for the dictionary alone', () {
    _repositories(refresh: 12, item: false);
    final r = _pickup();
    expect(r.exitCode, 0);
    expect('${r.stdout}', contains('waits for the next batch'));
    expect(_git(['rev-parse', 'HEAD']), _git(['rev-parse', 'origin/master']));
  });

  test('no refresh branch is not a failure', () {
    _repositories(refresh: 12);
    _git(['push', '-q', 'origin', '--delete', _refresh]);
    _git(['fetch', '-q', '--prune', 'origin']);
    final r = _pickup();
    expect(r.exitCode, 0);
    expect('${r.stdout}', contains('no refresh waiting'));
  });

  test('a refused push is reported and leaves the worktree as it was', () {
    _repositories(refresh: 12);
    final before = _git(['rev-parse', 'HEAD']);
    // A lane pushed in between: the push is no longer a fast-forward.
    _write('lib/c.txt', 'another item\n');
    _commit('another item');
    _git(['push', '-q', 'origin', _int]);
    _git(['reset', '-q', '--hard', before]);
    final r = _pickup();
    expect(r.exitCode, 1);
    expect('${r.stdout}', contains('DICTIONARY NOT REFRESHED'));
    expect(_git(['rev-parse', 'HEAD']), before);
    expect(_git(['status', '--porcelain']), isEmpty);
    expect(_onOrigin('lib/c.txt'), 'another item');
  });

  test('after_merge runs it, and a failure there does not stop the batch', () {
    final script = File('tool/factory/lead/after_merge.sh').readAsStringSync();
    expect(script, contains(r'bash "$S/dictionary_pickup.sh" "$IB"'));
    expect(script, contains('|| echo "dictionary step skipped"'));
  });
}
