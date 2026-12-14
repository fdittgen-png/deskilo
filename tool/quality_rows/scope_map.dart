// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which shards a change touches: the pure half of tool/quality_scope.dart,
// so the mapping is tested over sample path lists without git or a tree.
//
// A changed path selects:
//
//   full      the CI machinery first (ciMachinery: tool/quality_*,
//             scripts/test_shard_run.sh, scripts/quality_report.sh,
//             .github/**), whose change could narrow its own scope; the
//             workflow's scope job refuses the same paths before it runs
//             this map, so an older base map cannot miss them. Then
//             lib/core/**, lib/l10n/**, any non-Dart file under lib/,
//             pubspec.*, analysis_options*, tool/**, scripts/**, .github/**,
//             packages/**, assets/**, l10n.yaml, build.yaml, dart_test.yaml,
//             .flutter-version and test/flutter_test_config.dart: a change
//             that can reach every test, or the CI machinery itself
//   a test    test/**/*_test.dart: the shard that runs it (shardOf, the
//             plan's own rule)
//   importers lib/**.dart and test/**.dart helpers: the shards of every test
//             that imports the file, directly or through other files of
//             lib/ and test/ (import, export and part directives)
//   readers   any other path (supabase/**, docs/**, web/**, test fixtures …):
//             the shards of every test whose source names the path or one
//             of its folders in a string literal, and of their importers; a
//             non-Dart file under test/ also selects the tests of the nearest
//             folder up that holds any (goldens), and is `full` when no test
//             is found for it
//
// The gate shard always runs. `database` joins when the change classifier
// (tool/ci_classify) requires the database job for these paths, read as a
// pull request. An empty change list is `full`: nothing proves less.
import 'scope.dart';
import 'shard_of.dart';

/// The paths that run the scoped verdict itself: the calculator and its map,
/// the shard runner, the report and every workflow. A change to any of them
/// is `full`; quality.yml's scope job checks the same list (pinned by
/// test/lint/quality_shards_workflow_test.dart).
const ciMachinery = [
  'tool/quality_',
  'scripts/test_shard_run.sh',
  'scripts/quality_report.sh',
  '.github/',
];

/// Why [path] alone makes the run full, or null.
String? fullReason(String path) {
  for (final m in ciMachinery) {
    if (path.startsWith(m)) return '$path is CI machinery ($m)';
  }
  const prefixes = [
    'lib/core/',
    'lib/l10n/',
    'tool/',
    'scripts/',
    '.github/',
    'packages/',
    'assets/',
  ];
  const files = {
    'pubspec.yaml',
    'pubspec.lock',
    'l10n.yaml',
    'build.yaml',
    'dart_test.yaml',
    '.flutter-version',
    'test/flutter_test_config.dart',
  };
  for (final p in prefixes) {
    if (path.startsWith(p)) return '$path is under $p';
  }
  if (files.contains(path)) return '$path configures every test';
  if (path.startsWith('analysis_options')) return '$path configures analysis';
  if (path.startsWith('lib/') && !path.endsWith('.dart')) {
    return '$path is a non-Dart file of lib/';
  }
  return null;
}

final _directive = RegExp(r'''^\s*(?:import|export|part)\s+['"]''');
final _quotedUri = RegExp(r'''['"]([^'"\s]+\.dart)['"]''');

/// The import graph of lib/ and test/, and the test sources' text.
class RepoIndex {
  RepoIndex._(this.testFiles, this._importers, this._testSources);

  /// [sources]: every Dart file of lib/ and test/, repository-relative path
  /// to content. [package]: the app's package name (pubspec `name`).
  factory RepoIndex.fromSources(
    Map<String, String> sources, {
    String package = 'deskilo',
  }) {
    final importers = <String, Set<String>>{};
    for (final MapEntry(key: file, value: text) in sources.entries) {
      for (final line in text.split('\n')) {
        if (!_directive.hasMatch(line)) continue;
        for (final m in _quotedUri.allMatches(line)) {
          final target = resolveUri(file, m.group(1)!, package: package);
          if (target != null) importers.putIfAbsent(target, () => {}).add(file);
        }
      }
    }
    return RepoIndex._(
      [
        for (final f in sources.keys)
          if (f.startsWith('test/') && f.endsWith('_test.dart')) f,
      ]..sort(),
      importers,
      {
        for (final e in sources.entries)
          if (e.key.startsWith('test/')) e.key: e.value,
      },
    );
  }

  final List<String> testFiles;
  final Map<String, Set<String>> _importers;
  final Map<String, String> _testSources;

  /// [path] and every file that reaches it through directives.
  Set<String> reaching(Iterable<String> paths) {
    final seen = <String>{};
    final queue = [...paths];
    while (queue.isNotEmpty) {
      final p = queue.removeLast();
      if (!seen.add(p)) continue;
      queue.addAll(_importers[p] ?? const {});
    }
    return seen;
  }

  /// Test sources (tests and helpers) that name [path] or one of its folders
  /// in a string literal. A bare `lib` or `test` is never a folder name here:
  /// it would match nearly every source.
  Set<String> readersOf(String path) {
    final parts = path.split('/');
    final needles = <String>[
      for (var n = parts.length; n >= 1; n--)
        if (!(n == 1 && (parts.first == 'lib' || parts.first == 'test')))
          parts.take(n).join('/'),
    ];
    return {
      for (final MapEntry(key: file, value: text) in _testSources.entries)
        if (needles.any((s) => text.contains("'$s") || text.contains('"$s')))
          file,
    };
  }
}

/// The repository path [uri] names from [from], or null outside lib/ and
/// test/ (dart:, other packages).
String? resolveUri(String from, String uri, {String package = 'deskilo'}) {
  if (uri.startsWith('package:')) {
    final prefix = 'package:$package/';
    return uri.startsWith(prefix)
        ? 'lib/${uri.substring(prefix.length)}'
        : null;
  }
  if (uri.contains(':')) return null;
  final parts = from.split('/')..removeLast();
  for (final seg in uri.split('/')) {
    if (seg == '..') {
      if (parts.isEmpty) return null;
      parts.removeLast();
    } else if (seg != '.' && seg.isNotEmpty) {
      parts.add(seg);
    }
  }
  return parts.join('/');
}

/// The scope of a change: [changed] paths against [index].
/// [databaseRequired]: the change classifier's database verdict for them.
({QualityScope scope, List<String> reasons}) scopeFor(
  List<String> changed,
  RepoIndex index, {
  required bool databaseRequired,
}) {
  if (changed.isEmpty) {
    return (
      scope: QualityScope.full,
      reasons: ['no changed path: nothing proves less'],
    );
  }
  final shards = <String>{...alwaysInScope};
  final reasons = <String>[];
  final reached = <String>{};
  for (final path in changed) {
    final full = fullReason(path);
    if (full != null) return (scope: QualityScope.full, reasons: [full]);
    if (path.startsWith('test/') && path.endsWith('_test.dart')) {
      shards.add(shardOf(path));
      reached.add(path);
    } else if (path.endsWith('.dart') &&
        (path.startsWith('lib/') || path.startsWith('test/'))) {
      reached.add(path);
    } else {
      final readers = index.readersOf(path);
      if (path.startsWith('test/')) {
        // The tests of the nearest folder up that holds any (a golden in
        // goldens/ belongs to the tests beside that folder).
        var dir = path.substring(0, path.lastIndexOf('/') + 1);
        while (dir.length > 'test/'.length) {
          final here = index.testFiles.where((t) => t.startsWith(dir));
          if (here.isNotEmpty) {
            readers.addAll(here);
            break;
          }
          dir = dir.substring(0, dir.lastIndexOf('/', dir.length - 2) + 1);
        }
        if (readers.isEmpty) {
          return (
            scope: QualityScope.full,
            reasons: ['$path is a test file no test is known to read'],
          );
        }
      }
      reasons.add('$path: read by ${readers.length} test sources');
      reached.addAll(readers);
    }
  }
  for (final f in index.reaching(reached)) {
    if (f.startsWith('test/') && f.endsWith('_test.dart')) {
      shards.add(shardOf(f));
    }
  }
  if (databaseRequired) shards.add(databaseScope);
  final scope = QualityScope.parse(shards.join(','));
  return (scope: scope, reasons: reasons);
}
