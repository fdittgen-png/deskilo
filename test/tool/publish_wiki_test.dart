// SPDX-License-Identifier: AGPL-3.0-or-later
//
// `scripts/publish_wiki.py` copies docs/wiki to the published wiki after a
// merge. What it must never do is replace a text that somebody wrote on the
// wiki itself, or delete a page that exists only there. Each case here plays a
// small repository and a small wiki with its own server side.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const _hermetic = {
  'GIT_CONFIG_GLOBAL': '/dev/null',
  'GIT_CONFIG_SYSTEM': '/dev/null',
  'GIT_AUTHOR_NAME': 't',
  'GIT_AUTHOR_EMAIL': 't@example.com',
  'GIT_COMMITTER_NAME': 't',
  'GIT_COMMITTER_EMAIL': 't@example.com',
  'GITHUB_STEP_SUMMARY': '',
};

final _script = File('scripts/publish_wiki.py').absolute.path;

/// A repository with docs/wiki, the wiki's server side and a clone of it.
class _Play {
  _Play() : dir = Directory.systemTemp.createTempSync('publish-wiki-') {
    _git(dir.path, ['init', '-q', '-b', 'master', 'repo']);
    _git(dir.path, ['init', '-q', '-b', 'master', '--bare', 'server']);
    _git(dir.path, ['clone', '-q', 'server', 'wiki']);
  }

  final Directory dir;
  String get repo => '${dir.path}/repo';
  String get wiki => '${dir.path}/wiki';

  static String _git(String folder, List<String> args) {
    final run = Process.runSync('git', ['-C', folder, ...args], environment: _hermetic);
    expect(run.exitCode, 0, reason: 'git $args: ${run.stderr}');
    return '${run.stdout}'.trim();
  }

  void _write(String folder, Map<String, String> files) {
    for (final MapEntry(:key, :value) in files.entries) {
      File('$folder/$key')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(value);
    }
    _git(folder, ['add', '-A']);
    _git(folder, ['commit', '-q', '-m', 'x']);
  }

  /// One merge into the repository that changes these files of docs/wiki.
  void merge(Map<String, String> files) =>
      _write(repo, {for (final e in files.entries) 'docs/wiki/${e.key}': e.value});

  /// Somebody writes on the published wiki.
  void onWiki(Map<String, String> files) {
    _write(wiki, files);
    _git(wiki, ['push', '-q', 'origin', 'HEAD']);
  }

  ({int code, String said}) run([List<String> flags = const []]) {
    final run = Process.runSync(
      'python3',
      ['-I', _script, if (!flags.contains('--check')) wiki, ...flags],
      workingDirectory: repo,
      environment: _hermetic,
    );
    return (code: run.exitCode, said: '${run.stdout}${run.stderr}');
  }

  /// What a reader of the published wiki gets, or null without such a page.
  String? published(String file) {
    final run = Process.runSync('git', ['-C', '${dir.path}/server', 'show', 'master:$file'], environment: _hermetic);
    return run.exitCode == 0 ? '${run.stdout}' : null;
  }

  String get serverHead => _git('${dir.path}/server', ['rev-parse', 'master']);
}

void main() {
  late _Play play;
  setUp(() => play = _Play());
  tearDown(() => play.dir.deleteSync(recursive: true));

  const first = {'_Sidebar.md': '- [Home](Home)\n', 'Home.md': 'one\n'};

  test('an old page is brought up to date, a new one and its picture are added', () {
    play
      ..merge(first)
      ..onWiki({...first, 'Only-Here.md': 'kept\n'})
      ..merge({
        '_Sidebar.md': '- [Home](Home)\n- [More](More#part)\n',
        'Home.md': 'two\n',
        'More.md': '# Part\n<img src="images/a.b1.jpg">\n```\n[no link](Nowhere)\n```\n',
        'images/a.b1.jpg': 'picture',
        'images/unused.jpg': 'not shown',
        'User-Guide.md': 'lives on the guide site\n',
      });

    final result = play.run();
    expect(result.code, 0, reason: result.said);
    expect(play.published('Home.md'), 'two\n');
    expect(play.published('More.md'), startsWith('# Part'));
    expect(play.published('images/a.b1.jpg'), 'picture');
    expect(play.published('images/unused.jpg'), isNull);
    expect(play.published('User-Guide.md'), isNull);
    expect(play.published('Only-Here.md'), 'kept\n');
    expect(result.said, contains('Only on the wiki, left as they are: Only-Here.md.'));
  });

  test('what was written on the wiki itself stays, the rest is copied, and the run is red', () {
    play
      ..merge({...first, '_Sidebar.md': '[a](Home) [b](More)\n', 'More.md': 'm1\n'})
      ..onWiki({'_Sidebar.md': '[a](Home) [b](More)\n', 'Home.md': 'one, and a line by hand\n', 'More.md': 'm1\n'})
      ..merge({'Home.md': 'two\n', 'More.md': 'm2\n'});

    final result = play.run();
    expect(result.code, 1);
    expect(result.said, contains('Written on the wiki itself, so left as they are: Home.md.'));
    expect(play.published('Home.md'), 'one, and a line by hand\n');
    expect(play.published('More.md'), 'm2\n');

    // the second run must not take the copy of the first for a reason to replace it
    expect(play.run().code, 1);
    expect(play.published('Home.md'), 'one, and a line by hand\n');

    final chosen = play.run(['--overwrite']);
    expect(chosen.code, 0, reason: chosen.said);
    expect(play.published('Home.md'), 'two\n');
  });

  test('a text taken over from the wiki into docs/wiki is no longer one by hand', () {
    play
      ..merge(first)
      ..onWiki({...first, 'Home.md': 'by hand\n'})
      ..merge({'Home.md': 'by hand\n'})
      ..merge({'Home.md': 'by hand, and more\n'});
    final result = play.run();
    expect(result.code, 0, reason: result.said);
    expect(play.published('Home.md'), 'by hand, and more\n');
  });

  test('without a change nothing is written, and a dry run writes nothing either', () {
    play
      ..merge(first)
      ..onWiki(first);
    final before = play.serverHead;
    expect(play.run().said, contains('The wiki equals docs/wiki'));
    play.merge({'Home.md': 'two\n'});
    expect(play.run(['--dry-run']).said, contains('Home.md: brought up to date'));
    expect(play.serverHead, before);
  });

  test('a page that would be broken on the wiki stops the copy', () {
    play
      ..merge(first)
      ..onWiki(first)
      ..merge({
        'Home.md': '[g](User-Guide#x) [n](Nowhere) <img src="images/gone.jpg">\n',
        'Lost.md': 'in no list\n',
      });
    final result = play.run();
    expect(result.code, 1);
    expect(result.said, contains('Home.md links the guide User-Guide'));
    expect(result.said, contains('Home.md links Nowhere, which is no page'));
    expect(result.said, contains('Home.md shows images/gone.jpg, which is not in docs/wiki/images'));
    expect(result.said, contains('Lost.md is not listed in _Sidebar.md'));
    expect(play.published('Home.md'), 'one\n');
    expect(play.run(['--check']).code, 1);
  });

  test('a history that is cut off is no answer: nothing is copied', () {
    play
      ..merge(first)
      ..onWiki(first)
      ..merge({'Home.md': 'two\n'});
    Process.runSync('git', ['clone', '-q', '--depth', '1', 'file://${play.repo}', '${play.dir.path}/cut'], environment: _hermetic);
    final run = Process.runSync('python3', ['-I', _script, play.wiki], workingDirectory: '${play.dir.path}/cut', environment: _hermetic);
    expect(run.exitCode, 2);
    expect('${run.stderr}', contains('the history is cut off'));
    expect(play.published('Home.md'), 'one\n');
  });

  test('the pages of this repository are fit to be copied', () {
    final run = Process.runSync('python3', ['-I', _script, '--check'], environment: {'GITHUB_STEP_SUMMARY': ''});
    expect(run.exitCode, 0, reason: '${run.stdout}');
  });

  test('only the copying job on master may write', () {
    final workflow = loadYaml(File('.github/workflows/wiki.yml').readAsStringSync()) as YamlMap;
    expect(workflow['permissions'], {'contents': 'read'});
    expect((workflow['on'] as YamlMap).keys, ['push', 'workflow_dispatch']);
    expect(((workflow['on'] as YamlMap)['push'] as YamlMap)['branches'], ['master']);
    final job = (workflow['jobs'] as YamlMap)['copy'] as YamlMap;
    expect(job['if'], "github.ref == 'refs/heads/master'");
    expect(job['permissions'], {'contents': 'write'});
  });
}
