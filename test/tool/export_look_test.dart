// SPDX-License-Identifier: AGPL-3.0-or-later
//
// export_look.py names an import that another import of the same file makes unnecessary. A name that is left out with
// 'hide' does not come with that other import, so the import that brings it is needed.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('export-look'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// Commits [before], then [after] on top of it, and answers what the script says about the second commit.
  String look(Map<String, String> before, Map<String, String> after) {
    ProcessResult run(String program, List<String> args) => Process.runSync(
      program,
      args,
      workingDirectory: dir.path,
      environment: {
        for (final who in ['AUTHOR', 'COMMITTER']) ...{'GIT_${who}_NAME': 'a', 'GIT_${who}_EMAIL': 'a@example.test'},
        'GIT_CONFIG_GLOBAL': '/dev/null',
      },
    );
    void git(List<String> args) {
      final r = run('git', args);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    }

    git(['init', '-q', '.']);
    for (final files in [before, after]) {
      files.forEach(
        (path, text) => File('${dir.path}/$path')
          ..createSync(recursive: true)
          ..writeAsStringSync(text),
      );
      git(['add', '.']);
      git(['commit', '-q', '-m', 'step']);
    }
    final r = run('python3', [File('tool/factory/lane/export_look.py').absolute.path, 'HEAD~1', 'HEAD']);
    expect(r.stderr, isEmpty);
    return (r.stdout as String).trim();
  }

  const shapes = 'class Round {}\nclass Square {}\n';
  const imports = "import 'shapes.dart';\nimport 'kit.dart';\n";
  const usesBoth = '${imports}final all = [Round(), Square(), Kit()];\n';
  const usesOne = '${imports}final all = [Square(), Kit()];\n';
  const unnecessary = 'lib/page.dart:1: the import of lib/shapes.dart is unnecessary, lib/kit.dart brings its names';

  /// What is said of [page] once kit.dart begins with [export].
  String withExport(String export, String page) => look(
    {'lib/shapes.dart': shapes, 'lib/kit.dart': 'class Kit {}\n', 'lib/page.dart': page},
    {'lib/kit.dart': '$export\nclass Kit {}\n'},
  );

  test('an export of everything makes the import unnecessary', () {
    expect(withExport("export 'shapes.dart';", usesBoth), unnecessary);
  });

  test('a name the export hides keeps the import needed', () {
    expect(withExport("export 'shapes.dart' hide Round;", usesBoth), isEmpty);
  });

  test('a hidden name the file does not use changes nothing', () {
    expect(withExport("export 'shapes.dart' hide Round;", usesOne), unnecessary);
  });

  test('a name hidden further down the chain of exports stays hidden', () {
    expect(
      look(
        {'lib/shapes.dart': shapes, 'lib/kit.dart': 'class Kit {}\n', 'lib/page.dart': usesBoth},
        {
          'lib/middle.dart': "export 'shapes.dart' hide Round;\n",
          'lib/kit.dart': "export 'middle.dart' hide Other;\nclass Kit {}\n",
        },
      ),
      isEmpty,
    );
  });

  test('a name only a description refers to counts as used', () {
    final page = usesOne.replaceFirst('final all', '/// Everything but a [Round].\nfinal all');
    expect(withExport("export 'shapes.dart' hide Round;", page), isEmpty);
  });

  test('a name the other import hides keeps the import needed', () {
    final page = usesBoth.replaceFirst("'kit.dart'", "'kit.dart' hide Round");
    expect(withExport("export 'shapes.dart';", page), isEmpty);
  });
}
