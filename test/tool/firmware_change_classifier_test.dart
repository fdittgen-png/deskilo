// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4453 — a change to any repository file the till firmware's checks read
// runs those checks: the trigger paths of `CI · Till firmware` cover every
// tracked file its host tests (test/host/run.sh, run_ui.sh, the Python
// tests they call and what those import) and its build read, on pull
// requests and on pushes alike, and guide text (docs/wiki) runs nothing.
//
// The read list is derived from the scripts, the workflow's own steps and
// the CMake files, never written out here: a new fixture a host test
// reads, missing from the paths, fails this test.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const _workflow = '.github/workflows/till-firmware.yml';
const _runners = [
  'firmware/till/test/host/run.sh',
  'firmware/till/test/host/run_ui.sh',
];

/// `a/b/../c` → `a/c`; null when the path leaves the repository.
String? normalize(String path) {
  final out = <String>[];
  for (final part in path.split('/')) {
    if (part.isEmpty || part == '.') continue;
    if (part == '..') {
      if (out.isEmpty) return null;
      out.removeLast();
    } else {
      out.add(part);
    }
  }
  return out.join('/');
}

String _dirOf(String path) {
  final i = path.lastIndexOf('/');
  return i < 0 ? '' : path.substring(0, i);
}

String _join(String dir, String rel) => dir.isEmpty ? rel : '$dir/$rel';

/// A GitHub Actions path filter as a pattern: `**` crosses folders, `*`
/// and `?` do not.
RegExp globToRegExp(String glob) {
  final b = StringBuffer('^');
  for (var i = 0; i < glob.length; i++) {
    final c = glob[i];
    if (c == '*') {
      if (i + 1 < glob.length && glob[i + 1] == '*') {
        b.write('.*');
        i++;
      } else {
        b.write('[^/]*');
      }
    } else if (c == '?') {
      b.write('[^/]');
    } else {
      b.write(RegExp.escape(c));
    }
  }
  b.write(r'$');
  return RegExp(b.toString());
}

/// Whether [path] runs the workflow under [patterns] (a later `!pattern`
/// excludes what an earlier one included, as Actions reads them).
bool covered(String path, List<String> patterns) {
  var hit = false;
  for (final p in patterns) {
    if (p.startsWith('!')) {
      if (globToRegExp(p.substring(1)).hasMatch(path)) hit = false;
    } else if (globToRegExp(p).hasMatch(path)) {
      hit = true;
    }
  }
  return hit;
}

/// A path as tracked files: the file itself, or every file under a folder.
Iterable<String> _asTracked(String path, Set<String> tracked) sync* {
  if (tracked.contains(path)) {
    yield path;
    return;
  }
  final prefix = '$path/';
  yield* tracked.where((f) => f.startsWith(prefix));
}

/// The repository files a shell runner at [script] reads through its
/// variables: `here` is the script's folder, and `name="$var/rel"` names
/// another folder from a known one. Variables it cannot place (the ESP-IDF,
/// the run's temporary folder) are outside the repository.
Set<String> shellReads(String script, String text, Set<String> tracked) {
  final vars = <String, String>{};
  final assign = RegExp(r'''^\s*(\w+)=(.*)$''');
  final ref = RegExp(r'\$\{?(\w+)\}?((?:/[\w.\-]+)+)');
  final reads = <String>{};
  for (final line in text.split('\n')) {
    final a = assign.firstMatch(line);
    if (a != null) {
      final name = a.group(1)!, value = a.group(2)!;
      if (value.contains(r'dirname "$0"')) {
        vars[name] = _dirOf(script);
        continue;
      }
      final m = ref.firstMatch(value);
      final base = m == null ? null : vars[m.group(1)];
      if (base != null) {
        final p = normalize('$base${m!.group(2)}');
        if (p != null) vars[name] = p;
      } else {
        vars.remove(name);
      }
    }
    if (line.trimLeft().startsWith('#')) continue;
    for (final m in ref.allMatches(line)) {
      final base = vars[m.group(1)];
      if (base == null) continue;
      final p = normalize('$base${m.group(2)}');
      if (p != null) reads.addAll(_asTracked(p, tracked));
    }
  }
  return reads;
}

/// The repository files a Python script reads: the modules it imports
/// from beside it, and `os.path.join(DIR, "a", "b")` where DIR is its own
/// folder (`os.path.dirname(os.path.abspath(__file__))`) or a parent of it.
Set<String> pythonReads(String script, String text, Set<String> tracked) {
  final reads = <String>{};
  final dir = _dirOf(script);
  final imports = RegExp(
    r'^\s*(?:from\s+([\w.]+)\s+import|import\s+([\w., ]+))',
    multiLine: true,
  );
  for (final m in imports.allMatches(text)) {
    final names = m.group(1) != null ? [m.group(1)!] : m.group(2)!.split(',');
    for (final n in names) {
      final module = n.trim().split(' ').first.split('.').first;
      final f = _join(dir, '$module.py');
      if (tracked.contains(f)) reads.add(f);
    }
  }
  final dirs = <String, String>{};
  final placed = RegExp(r'^(\w+)\s*=\s*(.*__file__.*)$', multiLine: true);
  for (final m in placed.allMatches(text)) {
    final ups = 'os.path.dirname('.allMatches(m.group(2)!).length;
    var d = dir;
    for (var i = 1; i < ups; i++) {
      d = _dirOf(d);
    }
    if (ups > 0) dirs[m.group(1)!] = d;
  }
  final joins = RegExp(r'os\.path\.join\((\w+)((?:\s*,\s*"[^"]*")+)\)');
  for (final m in joins.allMatches(text)) {
    final base = dirs[m.group(1)];
    if (base == null) continue;
    final parts = RegExp(r'"([^"]*)"')
        .allMatches(m.group(2)!)
        .map((p) => p.group(1)!);
    final p = normalize([base, ...parts].join('/'));
    if (p != null) reads.addAll(_asTracked(p, tracked));
  }
  return reads;
}

/// The repository files a workflow's `run:` steps name, each relative to
/// the folder the step is in at that line (`cd dir`); a step that builds
/// (`idf.py`) reads its whole project folder.
Set<String> stepReads(Iterable<String> runs, Set<String> tracked) {
  final reads = <String>{};
  final token = RegExp(
    r'''(?:^|[\s"'=;(])((?:\.\./|[\w.\-]+/)*[\w.\-]+\.[A-Za-z0-9]+)(?=$|[\s"';)|])''',
  );
  for (final run in runs) {
    var cwd = '';
    for (final line in run.split('\n')) {
      final cd = RegExp(r'^\s*cd\s+([\w./\-]+)\s*$').firstMatch(line);
      if (cd != null) {
        cwd = normalize(_join(cwd, cd.group(1)!)) ?? cwd;
        continue;
      }
      if (RegExp(r'\bidf\.py\b').hasMatch(line) && cwd.isNotEmpty) {
        reads.addAll(_asTracked(cwd, tracked));
      }
      for (final m in token.allMatches(line)) {
        final p = normalize(_join(cwd, m.group(1)!));
        if (p != null && tracked.contains(p)) reads.add(p);
      }
    }
  }
  return reads;
}

/// What a CMake file reaches outside its own folder (`../…`).
Set<String> cmakeReads(String file, String text, Set<String> tracked) {
  final reads = <String>{};
  for (final m in RegExp(r'((?:\.\./)+[\w./\-]*)').allMatches(text)) {
    final p = normalize(_join(_dirOf(file), m.group(1)!));
    if (p != null) reads.addAll(_asTracked(p, tracked));
  }
  return reads;
}

Set<String> _tracked() {
  final r = Process.runSync('git', ['ls-files', '-z']);
  if (r.exitCode != 0) throw StateError('git ls-files: ${r.stderr}');
  return (r.stdout as String).split('\x00').where((f) => f.isNotEmpty).toSet();
}

List<String> _paths(YamlMap on, String event) => [
  for (final p in (on[event] as YamlMap)['paths'] as YamlList) '$p',
];

void main() {
  group('the readers', () {
    const tracked = {
      'fw/test/host/run.sh',
      'fw/test/host/a_test.c',
      'fw/main/a.c',
      'fw/comp/ota/u.c',
      'test/fixtures/v.json',
      'tools/flash.py',
      'tools/flash_test.py',
      'fw/l10n/en.json',
      'lib/outside.c',
    };

    test(
      'a shell runner: its folder, folders named from it, and nothing outside',
      () {
        final reads = shellReads('fw/test/host/run.sh', r'''
here=$(cd "$(dirname "$0")" && pwd)
idf=${IDF_PATH:-$HOME/esp/esp-idf}
ota="$here/../../comp/ota"
cc "$here/a_test.c" "$here/../../main/a.c" "$idf/components/json/cJSON.c" "$ota/u.c" -o "$out/a"
"$out/a" "$here/../../../test/fixtures/v.json"
# "$here/../../../lib/outside.c" in a comment is not read
python3 "$here/../../../tools/flash_test.py"
''', tracked);
        expect(reads, {
          'fw/test/host/a_test.c',
          'fw/main/a.c',
          'fw/comp/ota/u.c',
          'test/fixtures/v.json',
          'tools/flash_test.py',
        });
      },
    );

    test('a Python script: the modules beside it and the files it joins from its folder', () {
      expect(
        pythonReads(
          'tools/flash_test.py',
          'import os, sys\nfrom flash import decide\n',
          tracked,
        ),
        {'tools/flash.py'},
      );
      expect(
        pythonReads(
          'tools/flash.py',
          'ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))\n'
              'L10N = os.path.join(ROOT, "fw", "l10n")\n',
          tracked,
        ),
        {'fw/l10n/en.json'},
      );
    });

    test('a workflow step: paths from the step\'s folder, a build reads its project', () {
      expect(
        stepReads([
          'python3 tools/flash.py --check\ncd fw\nidf.py build\n',
        ], tracked),
        containsAll(['tools/flash.py', 'fw/main/a.c', 'fw/l10n/en.json']),
      );
      expect(
        stepReads(['cd fw\npython3 tools/flash.py\n'], tracked),
        isEmpty,
        reason: 'after cd fw, tools/flash.py is fw/tools/flash.py',
      );
    });

    test('a CMake file reaching outside its folder', () {
      expect(
        cmakeReads(
          'fw/CMakeLists.txt',
          'EMBED_FILES "../lib/outside.c"',
          tracked,
        ),
        {'lib/outside.c'},
      );
      expect(
        cmakeReads('fw/CMakeLists.txt', 'set(src "main.c")', tracked),
        isEmpty,
      );
    });

    test('path filters as Actions reads them', () {
      expect(covered('fw/a/b/c.c', ['fw/**']), isTrue);
      expect(covered('tools/a/b.py', ['tools/*.py']), isFalse);
      expect(covered('tools/b.py', ['tools/*.py']), isTrue);
      expect(covered('fw/x.md', ['fw/**', '!fw/*.md']), isFalse);
    });
  });

  group('CI · Till firmware', () {
    final tracked = _tracked();
    final doc = loadYaml(File(_workflow).readAsStringSync()) as YamlMap;
    final on = doc['on'] as YamlMap;
    final pr = _paths(on, 'pull_request');
    final push = _paths(on, 'push');

    Set<String> reads() {
      final all = <String>{_workflow, ..._runners};
      final runs = <String>[
        for (final job in (doc['jobs'] as YamlMap).values)
          for (final step in (job as YamlMap)['steps'] as YamlList)
            if ((step as YamlMap)['run'] != null) '${step['run']}',
      ];
      all.addAll(stepReads(runs, tracked));
      for (final r in _runners) {
        all.addAll(shellReads(r, File(r).readAsStringSync(), tracked));
      }
      // what the Python files read, and what those read in turn
      var fresh = all.where((f) => f.endsWith('.py')).toSet();
      while (fresh.isNotEmpty) {
        final next = <String>{};
        for (final f in fresh) {
          next.addAll(pythonReads(f, File(f).readAsStringSync(), tracked));
        }
        fresh = next.difference(all);
        all.addAll(fresh);
      }
      for (final f in tracked.where(
        (f) => f.startsWith('firmware/till/') && f.endsWith('CMakeLists.txt'),
      )) {
        all.addAll(cmakeReads(f, File(f).readAsStringSync(), tracked));
      }
      return all;
    }

    test('pull requests and pushes watch the same paths', () {
      expect(push, pr);
    });

    test('every file the host tests and the build read runs the workflow', () {
      final all = reads();
      expect(
        all.where((f) => !f.startsWith('firmware/till/')),
        isNotEmpty,
        reason: 'the readers found nothing outside the firmware folder: they are broken',
      );
      for (final event in [('pull_request', pr), ('push', push)]) {
        final missed = [
          for (final f in all.toList()..sort())
            if (!covered(f, event.$2)) f,
        ];
        expect(
          missed,
          isEmpty,
          reason:
              'read by the firmware checks, but a change to it alone runs nothing on ${event.$1}',
        );
      }
    });

    test('guide text runs nothing', () {
      final docs = tracked.where((f) => f.startsWith('docs/wiki/')).toList();
      expect(docs, isNotEmpty);
      expect([
        for (final f in docs)
          if (covered(f, pr) || covered(f, push)) f,
      ], isEmpty);
    });
  });
}
