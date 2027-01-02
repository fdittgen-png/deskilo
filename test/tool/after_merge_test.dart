// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What happens after a batch is merged: the real
// `tool/factory/lead/after_merge.sh` over real git repositories. The merge
// queue may put an item onto the next integration branch in the very minute
// the script writes there. Everything that could reach a server is a stub.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _next = 'int/v3-r2';

late Directory _tmp;
String get _seed => '${_tmp.path}/seed';
String get _origin => '${_tmp.path}/origin.git';

Map<String, String> get _env => {
  'HOME': _tmp.path,
  'PATH': '${_tmp.path}/bin:${Platform.environment['PATH']}',
  'LEAD_TOOLS': '${Directory.current.path}/tool/factory/lead',
  'FACTORY_MAIN_WT': '${_tmp.path}/main',
  'FACTORY_ROOT': '${_tmp.path}/root',
  'TMPDIR': _tmp.path,
  'MS': 'v3',
  'AM_WAIT': '0',
  for (final who in ['AUTHOR', 'COMMITTER']) ...{
    'GIT_${who}_NAME': 'ci',
    'GIT_${who}_EMAIL': 'ci@example.invalid',
  },
};

String _git(List<String> args, {String? at}) {
  final r = Process.runSync('git', [
    '-C',
    at ?? _seed,
    ...args,
  ], environment: _env);
  if (r.exitCode != 0) throw StateError('git $args: ${r.stderr}');
  return '${r.stdout}'.trim();
}

void _write(String path, String text) => File('$_seed/$path')
  ..createSync(recursive: true)
  ..writeAsStringSync(text);

void _script(String path, String text) {
  File(path)
    ..createSync(recursive: true)
    ..writeAsStringSync('#!/bin/bash\n$text');
  Process.runSync('chmod', ['+x', path]);
}

void _commit(String message) {
  _git(['add', '-A']);
  _git(['commit', '-q', '-m', message]);
}

/// Batch 1 is squashed into master and batch 2 holds one item. In the next
/// [late] pushes to batch 2 another item arrives there first. The web app of
/// master asks for version 2, and the server answers [server].
void _repositories({required int late, String server = 'echo 2'}) {
  _git(['init', '-q', '--bare', _origin], at: _tmp.path);
  _git(['init', '-q', '-b', 'master', _seed], at: _tmp.path);
  _git(['remote', 'add', 'origin', _origin]);
  _write('supabase/migrations/1_a.sql', 'select 1;\n');
  _write('supabase/APPLIED.sha256', 'x  1_a.sql\n');
  _write(
    'lib/core/instance/schema_compatibility.dart',
    'const int requiredSchemaVersion = 2;\n',
  );
  _write(
    'lib/core/backend/backend_config.dart',
    "  static const String referenceUrl = 'https://server.invalid';\n"
        "  static const String referenceKey =\n      'sb_publishable_x';\n",
  );
  _commit('base');
  _git(['checkout', '-q', '-b', 'int/v3-r1']);
  _write('supabase/migrations/2_b.sql', 'select 2;\n');
  _commit('an item with a migration');
  final head = _git(['rev-parse', 'HEAD']);
  _git(['checkout', '-q', '-b', _next]);
  _write('lib/next.txt', 'an item of batch 2\n');
  _commit('an item of batch 2');
  _git(['checkout', '-q', 'master']);
  _git(['merge', '-q', '--squash', 'int/v3-r1']);
  _git(['commit', '-q', '-m', 'batch 1']);
  _git(['push', '-q', 'origin', 'master', 'int/v3-r1', _next]);
  for (final clone in ['main', 'root', 'queue']) {
    _git(['clone', '-q', _origin, '${_tmp.path}/$clone'], at: _tmp.path);
  }

  final bin = '${_tmp.path}/bin';
  _script('$bin/supabase', 'exit 0\n');
  _script('$bin/curl', '$server\n');
  _script(
    '$bin/gh',
    'echo "\$*" >> "${_tmp.path}/asked"\n'
        '[ "\$1" = pr ] && echo "MERGED $head"; exit 0\n',
  );
  _script('$bin/dart', 'echo "x  2_b.sql" >> supabase/APPLIED.sha256\n');
  File('${_tmp.path}/late').writeAsStringSync('$late');
  _script('${_tmp.path}/main/.git/hooks/pre-push', '''
grep -q "$_next" || exit 0
n=\$(cat "${_tmp.path}/late"); [ "\$n" -gt 0 ] || exit 0
echo \$((n - 1)) > "${_tmp.path}/late"; unset GIT_DIR
cd "${_tmp.path}/queue" && git fetch -q && git checkout -q -B x "origin/$_next"
echo late > "late\$n.txt" && git add -A && git commit -qm "late \$n"
git push -q origin "HEAD:$_next"
''');
}

ProcessResult _afterMerge() => Process.runSync('bash', [
  '${Directory.current.path}/tool/factory/lead/after_merge.sh',
  '1',
  '9',
], environment: _env);

/// Whether the web app was sent off, and with the commit that was compared.
bool _published() => File('${_tmp.path}/asked').readAsStringSync().contains(
  'workflow run web.yml -f ref=${_git(['rev-parse', 'master'])} ',
);

String _onNext(String path) => _git(['show', '$_next:$path'], at: _origin);

bool _linked() =>
    Process.runSync('git', [
      '-C',
      _origin,
      'merge-base',
      '--is-ancestor',
      'master',
      _next,
    ]).exitCode ==
    0;

void main() {
  setUp(() => _tmp = Directory.systemTemp.createTempSync('after_merge'));
  tearDown(() => _tmp.deleteSync(recursive: true));

  test('an item that arrives between reading and writing is kept, and every '
      'step is done', () {
    _repositories(late: 1);
    final r = _afterMerge();
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    expect('${r.stdout}', contains('AFTER_MERGE 1 DONE'));
    expect(_linked(), isTrue);
    expect(_onNext('supabase/APPLIED.sha256'), contains('2_b.sql'));
    expect(_onNext('late1.txt'), 'late');
    expect(_onNext('lib/next.txt'), 'an item of batch 2');
  });

  test('the web app is published when the server has the version it asks for', () {
    _repositories(late: 0);
    final r = _afterMerge();
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    expect(_published(), isTrue);
  });

  for (final (what, server) in [
    ('has an older database', 'echo 1'),
    ('has a newer database', 'echo 3'),
    ('does not answer', 'exit 22'),
    ('answers with something else', 'echo "{}"'),
  ]) {
    test('the web app is not published when the server $what; the rest of '
        'the work is done', () {
      _repositories(late: 0, server: server);
      final r = _afterMerge();
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect('${r.stdout}', contains('WEB APP NOT PUBLISHED'));
      expect('${r.stdout}', contains('AFTER_MERGE 1 DONE'));
      expect(_published(), isFalse);
      expect(_linked(), isTrue);
    });
  }

  test('a step that stays undone after three tries is named, and the script '
      'does not say it is done', () {
    _repositories(late: 99);
    final r = _afterMerge();
    expect(r.exitCode, 6, reason: '${r.stdout}${r.stderr}');
    expect(
      '${r.stdout}',
      contains(
        'AFTER_MERGE 1 INCOMPLETE: link of r2 to master, '
        'record of the applied migrations',
      ),
    );
    expect('${r.stdout}', isNot(contains('AFTER_MERGE 1 DONE')));
    expect(_linked(), isFalse);
  });
}
