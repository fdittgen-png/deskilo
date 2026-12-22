// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Bundled test entrypoints for one quality shard (scripts/test_shard_run.sh).
//
//   generate  --files <list> --shard <id> --bundles <n> --dir <build/test_bundles>
//             --manifest <json> --args <list> [--processes <n>]
//       Writes up to n entrypoints under dir for the files that may share an
//       isolate, the manifest that maps each entrypoint to its files, and the
//       arguments of the bundled `flutter test` (entrypoints and the files that
//       run alone, the longest first; bundles of neighbouring files start in
//       different rounds of the n processes). Prints every file left alone, with
//       its reason.
//   unbundle  --manifest <json> --stream <jsonl> --exit-code <n> --out <jsonl>
//             --rerun <list>
//       Rewrites the bundled stream as one suite per file (writes --out only
//       when it could) and lists the files to run again alone.
//   merge     --manifest <json> [--bundled <jsonl>] --rerun-stream <jsonl>
//             --rerun <list> --out <jsonl>
//       Joins the kept files and the lone rerun into one stream, prints a
//       BUNDLE LEAK warning per file red only when bundled, and exits 1 when a
//       kept file (one that ran alone the first time) is red.
//   lcov      --in <lcov> --in <lcov> … --out <lcov>
//       The union of the reports (tool/quality_rows/lcov_merge.dart).
//   seconds   --in <jsonl> --in <jsonl> … --out tool/test_bundles/seconds.txt
//       Writes the table the bundles are cut by, from the streams of one
//       complete run (tool/test_bundles/weights.dart).
import 'dart:convert';
import 'dart:io';

import 'quality_rows/lcov_merge.dart';
import 'test_bundles/scan.dart';
import 'test_bundles/stream.dart';
import 'test_bundles/weights.dart';

void main(List<String> args) => exitCode = run(args);

int run(List<String> args) {
  String? option(String name) {
    final i = args.indexOf('--$name');
    return i < 0 || i + 1 >= args.length ? null : args[i + 1];
  }

  List<String> options(String name) => [
    for (var i = 0; i + 1 < args.length; i++)
      if (args[i] == '--$name') args[i + 1],
  ];

  switch (args.isEmpty ? '' : args.first) {
    case 'generate':
      return _generate(option);
    case 'unbundle':
      return _unbundle(option);
    case 'merge':
      return _merge(option);
    case 'lcov':
      final out = option('out');
      final ins = options('in').where((p) => File(p).existsSync()).toList();
      if (out == null || ins.isEmpty) {
        return _usage('lcov needs --in and --out');
      }
      try {
        File(out).writeAsStringSync(
          mergeLcov([
            for (final p in ins) File(p).readAsStringSync(),
          ], root: Directory.current.path),
        );
        return 0;
      } on LcovFormatException catch (e) {
        stderr.writeln('::error::LCOV merge: ${e.message}');
        return 1;
      }
    case 'seconds':
      final out = option('out');
      final ins = options('in');
      if (out == null || ins.isEmpty) {
        return _usage('seconds needs --in and --out');
      }
      final streams = [for (final p in ins) File(p).readAsStringSync()];
      _write(out, secondsTable(measuredSeconds(streams)));
      return 0;
    default:
      return _usage(
        '(generate | unbundle | merge | lcov | seconds) …  (see the header)',
      );
  }
}

List<String> _lines(String path) => File(path).existsSync()
    ? [
        for (final l in File(path).readAsLinesSync())
          if (l.trim().isNotEmpty) l.trim(),
      ]
    : const [];

void _write(String path, String text) => File(path)
  ..parent.createSync(recursive: true)
  ..writeAsStringSync(text);

BundleManifest _manifest(String path) => BundleManifest.fromJson(
  jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>,
);

int _generate(String? Function(String) option) {
  final filesPath = option('files');
  final shard = option('shard');
  final count = int.tryParse(option('bundles') ?? '');
  final dir = option('dir');
  final manifestPath = option('manifest');
  final argsPath = option('args');
  final processes = int.tryParse(option('processes') ?? '1');
  if ([filesPath, shard, count, dir, manifestPath, argsPath].contains(null)) {
    return _usage(
      'generate needs --files, --shard, --bundles, --dir, --manifest, --args',
    );
  }
  if (processes == null || processes < 1) {
    return _usage('--processes is the number of test processes, 1 or more');
  }
  if (dir!.startsWith('test/')) {
    return _usage(
      '--dir must be outside test/: the checks of the test tree would read '
      'the entrypoints',
    );
  }
  const configPath = 'test/flutter_test_config.dart';
  final config = File(configPath).existsSync() ? configPath : null;
  final files = _lines(filesPath!)..sort();
  final dirs = configDirs();
  final alone = <String, String>{};
  final shared = <String>[];
  final measured = File('tool/test_bundles/seconds.txt');
  final weights = TestWeights.parse(
    measured.existsSync() ? measured.readAsStringSync() : '',
  );
  final weight = <String, int>{};
  for (final f in files) {
    final source = File(f).readAsStringSync();
    weight[f] = weights.of(f, source.length);
    final why = unbundleableReason(f, source, configDirs: dirs);
    why == null ? shared.add(f) : alone[f] = why;
  }
  final bundles = <String, List<String>>{};
  // A bundle of one file saves nothing: such a file runs alone.
  for (final (i, members) in chunk(shared, count!, (f) => weight[f]!).indexed) {
    if (members.length < 2) {
      alone[members.single] = 'the only file of its bundle';
      continue;
    }
    final path = '$dir/${shard}_$i.dart';
    _write(path, bundleSource(path, members, config: config));
    bundles[path] = members;
  }
  _write(
    manifestPath!,
    '${const JsonEncoder.withIndent('  ').convert(BundleManifest(bundles: bundles, files: files).toJson())}\n',
  );
  // The runner starts them in this order: a long file started last would run on
  // alone after every other process has ended.
  final expected = {
    for (final f in alone.keys) f: weight[f]!,
    for (final MapEntry(:key, :value) in bundles.entries)
      key: value.fold(0, (sum, f) => sum + weight[f]!),
  };
  // Bundles last about as long as each other, so which of them starts first is
  // free: neighbours are kept apart, for the memory.
  final paths = bundles.keys.toList();
  final next = neighboursApart(paths.length, processes).iterator;
  final order = [
    for (final a in longestFirst(expected))
      if (bundles.containsKey(a)) paths[(next..moveNext()).current] else a,
  ];
  _write(argsPath!, order.map((a) => '$a\n').join());
  final inBundles = bundles.values.fold(0, (n, m) => n + m.length);
  stdout.writeln(
    '$shard: $inBundles files in ${bundles.length} bundles, '
    '${alone.length} alone',
  );
  for (final e in alone.entries) {
    stdout.writeln('  alone: ${e.key}: ${e.value}');
  }
  return 0;
}

int _unbundle(String? Function(String) option) {
  final manifestPath = option('manifest');
  final streamPath = option('stream');
  final exit = int.tryParse(option('exit-code') ?? '');
  final out = option('out');
  final rerun = option('rerun');
  if ([manifestPath, streamPath, exit, out, rerun].contains(null)) {
    return _usage(
      'unbundle needs --manifest, --stream, --exit-code, --out, --rerun',
    );
  }
  final manifest = _manifest(manifestPath!);
  final f = File(streamPath!);
  final r = unbundle(
    manifest,
    f.existsSync() ? f.readAsStringSync() : null,
    exit!,
  );
  if (r.stream != null) _write(out!, r.stream!);
  _write(rerun!, r.rerun.map((p) => '$p\n').join());
  for (final p in r.problems) {
    stdout.writeln('the whole shard runs again alone: $p');
  }
  stdout.writeln(
    'bundled run: ${r.rerun.length} of ${manifest.files.length} files to run again alone',
  );
  return 0;
}

int _merge(String? Function(String) option) {
  final manifestPath = option('manifest');
  final rerunStream = option('rerun-stream');
  final rerun = option('rerun');
  final out = option('out');
  if ([manifestPath, rerunStream, rerun, out].contains(null)) {
    return _usage('merge needs --manifest, --rerun-stream, --rerun, --out');
  }
  final bundledPath = option('bundled');
  final bundled = bundledPath != null && File(bundledPath).existsSync()
      ? File(bundledPath).readAsStringSync()
      : null;
  final again = File(rerunStream!);
  final result = merge(
    manifest: _manifest(manifestPath!),
    bundled: bundled,
    rerun: again.existsSync() ? again.readAsStringSync() : '',
    rerunFiles: _lines(rerun!),
  );
  _write(out!, result.stream);
  for (final leak in result.leaks) {
    stdout
      ..writeln('BUNDLE LEAK: $leak')
      ..writeln(
        '::warning title=BUNDLE LEAK::$leak — a test fix (shared state between '
        'files), not a failure of the change; the verdict is the lone run',
      );
  }
  return result.keptGreen ? 0 : 1;
}

int _usage(String message) {
  stderr.writeln('test_bundles: $message');
  return 2;
}
