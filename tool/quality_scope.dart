// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The scope a queue run of the quality workflow needs: `full`, or the comma
// list of shard ids (and `database`, `topology`) the change between two
// commits touches.
//
//   dart tool/quality_scope.dart --base <sha> --head <sha> [--root <dir>]
//
// <dir> (default `.`) is a checkout of <head>: its working tree is read for
// the import graph and the tests' sources. It prints ONE line on stdout,
// `full` or e.g. `gate,money,rest,database`, and the reasons on stderr.
//
// quality.yml's scope job runs it on a dispatch on train/* or check/* only,
// from a checkout of the BASE (the merge base with the newest int/v3-r*),
// with --root on the head: the head under test diffs base..head but never
// supplies the code that decides its own scope. Every other run is full.
// Any doubt prints `full` and still exits 0: the head not checked out, a diff
// git could not write, an unreadable tree. Usage errors exit 2.
//
// It imports no package (only dart:io and relative files), so a bare
// `dart tool/quality_scope.dart` works in a checkout whose packages were
// never resolved.
//
// The mapping is tool/quality_rows/scope_map.dart; the scope's spelling and
// the shards that always run are tool/quality_rows/scope.dart; whether the SQL
// jobs and the topology join is the change classifier's verdict on each
// (tool/ci_classify) for these paths, read as a pull request.
import 'dart:io';

import 'ci_classify/classify.dart';
import 'ci_classify/closure.dart';
import 'quality_rows/scope.dart';
import 'quality_rows/scope_map.dart';

void main(List<String> args) => exitCode = run(args);

int run(List<String> args, {String defaultRoot = '.'}) {
  String? option(String name) {
    final i = args.indexOf('--$name');
    return i < 0 || i + 1 >= args.length ? null : args[i + 1];
  }

  final root = option('root') ?? defaultRoot;
  final base = option('base');
  final head = option('head');
  if (base == null || head == null) {
    stderr.writeln(
      'usage: dart tool/quality_scope.dart --base <sha> --head <sha> '
      '[--root <dir>]',
    );
    return 2;
  }
  int full(String why) {
    stderr.writeln('quality scope: full ($why)');
    stdout.writeln('full');
    return 0;
  }

  String? git(List<String> a) {
    final r = Process.runSync('git', ['-C', root, ...a]);
    return r.exitCode == 0 ? '${r.stdout}' : null;
  }

  final headSha = git(['rev-parse', '--verify', '$head^{commit}'])?.trim();
  final checkedOut = git(['rev-parse', 'HEAD'])?.trim();
  if (headSha == null) return full('the head $head cannot be resolved');
  if (headSha != checkedOut) {
    return full('the working tree is not the head $head');
  }
  final diff = git(['diff', '--name-only', '--no-renames', '-z', base, head]);
  if (diff == null) return full('git diff $base $head failed');
  final changed = diff.split('\u0000').where((p) => p.isNotEmpty).toList();

  final Map<String, String> sources;
  try {
    sources = _dartSources(root);
  } on FileSystemException catch (e) {
    return full('the tree cannot be read: ${e.message}');
  }
  final verdicts = classify(
    ChangeSet(
      paths: changed,
      baseKnown: true,
      event: 'pull_request',
      closure: (jobs) => databaseClosure(root, jobs: jobs),
    ),
  );
  final server = [
    for (final v in verdicts)
      if (serverScopeIds.contains(v.discipline)) v,
  ];
  final result = scopeFor(
    changed,
    RepoIndex.fromSources(sources),
    serverJobs: {
      for (final v in server)
        if (v.required) v.discipline,
    },
  );
  for (final r in result.reasons) {
    stderr.writeln('quality scope: $r');
  }
  for (final v in server) {
    stderr.writeln(
      'quality scope: ${v.discipline} ${v.required ? 'required' : 'not required'} (${v.reason})',
    );
  }
  stdout.writeln(result.scope.text);
  return 0;
}

/// Every Dart file under lib/ and test/, repository-relative.
Map<String, String> _dartSources(String root) {
  final out = <String, String>{};
  for (final top in const ['lib', 'test']) {
    final dir = Directory('$root/$top');
    if (!dir.existsSync()) continue;
    for (final e in dir.listSync(recursive: true, followLinks: false)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      var rel = e.path.substring(root.length);
      while (rel.startsWith('/')) {
        rel = rel.substring(1);
      }
      out[rel] = e.readAsStringSync();
    }
  }
  return out;
}
