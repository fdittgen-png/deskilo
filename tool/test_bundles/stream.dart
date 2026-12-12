// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A bundled run's reporter stream, read back as one suite per test file.
//
// A bundle is one suite whose tests sit under one top-level group per file,
// named by the file's path (scan.dart). [unbundle] rewrites that stream into
// the stream the files would have written alone: one `suite` per file, each
// test in its file's suite with the path prefix taken off its name, and the
// bundle's load replayed for every member. Everything downstream (the rows,
// the envelope's checks that every selected file ran exactly once, the
// timings) reads the result as it reads an unbundled run.
//
// [unbundle] also says which files must run again ALONE: every bundled file
// with a failed or unfinished test, every member of a bundle that failed to
// load, and every file of the shard when the stream cannot be trusted. A file
// that already ran alone is never rerun: its first run is its verdict.
// [merge] joins the kept files of the bundled run with the lone rerun into one
// stream, and names each BUNDLE LEAK: a file red bundled and green alone.
import 'dart:convert';

/// Bundle path -> its member files, plus every file of the shard.
class BundleManifest {
  BundleManifest({required this.bundles, required this.files});

  final Map<String, List<String>> bundles;

  /// Every file the shard runs, bundled or alone, sorted.
  final List<String> files;

  Map<String, String> get bundleOf => {
    for (final e in bundles.entries)
      for (final f in e.value) f: e.key,
  };

  Map<String, Object?> toJson() => {'bundles': bundles, 'files': files};

  factory BundleManifest.fromJson(Map<String, dynamic> j) => BundleManifest(
    bundles: {
      for (final e in (j['bundles'] as Map<String, dynamic>).entries)
        e.key: [for (final f in e.value as List) f as String],
    },
    files: [for (final f in j['files'] as List) f as String],
  );
}

class UnbundleResult {
  UnbundleResult(this.stream, this.rerun, this.problems);

  /// The per-file stream; null when the bundled stream was unusable.
  final String? stream;

  /// Files to run again alone, sorted.
  final List<String> rerun;

  /// Why the whole shard reruns, when it does.
  final List<String> problems;
}

String relativeTestPath(String path) {
  if (path.startsWith('test/')) return path;
  final i = path.indexOf('/test/');
  return i < 0 ? path : path.substring(i + 1);
}

List<Map<String, dynamic>> _events(String text, List<String> problems) {
  final out = <Map<String, dynamic>>[];
  for (final line in const LineSplitter().convert(text)) {
    if (line.trim().isEmpty) continue;
    Object? e;
    try {
      e = jsonDecode(line);
    } on FormatException {
      e = null;
    }
    if (e is Map<String, dynamic>) {
      out.add(e);
    } else {
      problems.add('a line of the stream is not an event');
    }
  }
  return out;
}

/// What one file's tests did.
class FileState {
  int started = 0;
  int finished = 0;
  int failed = 0;
  bool loadFailed = false;
  bool get green => !loadFailed && failed == 0 && started == finished;
}

/// Rewrites a bundled stream; see the file header. [exitCode] is the bundled
/// process's exit: a red exit with no red file reruns everything.
UnbundleResult unbundle(BundleManifest manifest, String? text, int exitCode) {
  final problems = <String>[];
  UnbundleResult all() => UnbundleResult(null, [...manifest.files], problems);
  if (text == null || text.trim().isEmpty) {
    problems.add('the bundled run wrote no stream');
    return all();
  }
  final out = <String>[];
  final fileSuite = <String, int>{};
  final suiteOf = <int, String>{}; // original suite id -> file or bundle
  final groupFile = <int, String>{};
  final testFile = <int, String>{};
  final loading = <int, String>{}; // original loading test id -> bundle
  final state = {for (final f in manifest.files) f: FileState()};
  var nextSuite = 0;
  var nextTest = 1 << 30;
  var done = false;
  var success = false;

  int suiteFor(String file, Object? time, [Object? platform]) =>
      fileSuite.putIfAbsent(file, () {
        out.add(
          jsonEncode({
            'suite': {'id': nextSuite, 'platform': platform, 'path': file},
            'type': 'suite',
            'time': time,
          }),
        );
        return nextSuite++;
      });

  for (final e in _events(text, problems)) {
    final time = e['time'];
    try {
      switch (e['type']) {
        case 'start':
          out.add(jsonEncode(e));
        case 'allSuites':
          out.add(jsonEncode({...e, 'count': manifest.files.length}));
        case 'suite':
          final suite = e['suite'] as Map<String, dynamic>;
          final raw = '${suite['path']}';
          final path =
              manifest.bundles.keys
                  .where((k) => raw == k || raw.endsWith('/$k'))
                  .firstOrNull ??
              relativeTestPath(raw);
          suiteOf[suite['id'] as int] = path;
          for (final f in manifest.bundles[path] ?? [path]) {
            if (!state.containsKey(f)) {
              problems.add('the stream ran $f, which the shard did not select');
            }
            suiteFor(f, time, suite['platform']);
          }
        case 'group':
          final g = e['group'] as Map<String, dynamic>;
          final members = manifest.bundles[suiteOf[g['suiteID'] as int]];
          if (members == null) continue;
          final name = '${g['name']}';
          final file =
              groupFile[g['parentID']] ??
              (members.contains(name) ? name : null);
          if (file != null) groupFile[g['id'] as int] = file;
        case 'testStart':
          final t = e['test'] as Map<String, dynamic>;
          final id = t['id'] as int;
          final path = suiteOf[t['suiteID'] as int];
          if (path == null) {
            problems.add('a test started in an unknown suite');
            continue;
          }
          final members = manifest.bundles[path];
          final name = '${t['name']}';
          var file = path;
          var newName = name;
          if (members != null && name.startsWith('loading ')) {
            loading[id] = path;
            file = members.first;
            newName = 'loading $file';
          } else if (members != null) {
            final hit = [
              for (final g in t['groupIDs'] as List)
                if (groupFile[g] != null) groupFile[g]!,
            ];
            if (hit.isEmpty) {
              problems.add('test "$name" of $path is under no file group');
              continue;
            }
            file = hit.first;
            if (name.startsWith('$file ')) {
              newName = name.substring(file.length + 1);
            }
          }
          testFile[id] = file;
          state[file]?.started++;
          out.add(
            jsonEncode({
              ...e,
              'test': {
                ...t,
                'name': newName,
                'suiteID': suiteFor(file, time),
                'groupIDs': const <int>[],
              },
            }),
          );
        case 'testDone':
          final id = e['testID'] as int;
          final file = testFile[id];
          if (file == null) {
            problems.add('test $id finished without having started');
            continue;
          }
          final failed = e['result'] != 'success';
          state[file]!.finished += 1;
          final bundle = loading[id];
          if (bundle == null) {
            if (failed) state[file]!.failed++;
          } else {
            for (final f in manifest.bundles[bundle]!) {
              if (failed) state[f]!.loadFailed = true;
              if (f == file) continue;
              final replica = nextTest++;
              out
                ..add(
                  jsonEncode({
                    'test': {
                      'id': replica,
                      'name': 'loading $f',
                      'suiteID': suiteFor(f, time),
                      'groupIDs': const <int>[],
                    },
                    'type': 'testStart',
                    'time': time,
                  }),
                )
                ..add(jsonEncode({...e, 'testID': replica}));
            }
          }
          out.add(jsonEncode(e));
        case 'print' || 'error':
          if (e['testID'] == null) {
            if (e['type'] == 'error') {
              problems.add('an error outside any test: ${e['error']}');
            }
          } else if (testFile.containsKey(e['testID'])) {
            out.add(jsonEncode(e));
          }
        case 'done':
          done = true;
          success = e['success'] == true;
          out.add(jsonEncode(e));
        case 'debug':
          break;
        default:
          problems.add('unknown event type "${e['type']}"');
      }
    } on TypeError {
      problems.add('a malformed ${e['type']} event');
    }
  }
  if (!done) problems.add('the bundled stream never reached "done"');
  for (final f in manifest.files) {
    if (!fileSuite.containsKey(f)) problems.add('$f never loaded');
  }
  if (problems.isNotEmpty) return all();
  final bundled = manifest.bundleOf;
  final red = [
    for (final f in manifest.files)
      if (!state[f]!.green) f,
  ];
  if (red.isEmpty && (exitCode != 0 || !success)) {
    problems.add(
      'the bundled run exited $exitCode (success: $success) with no red file',
    );
    return all();
  }
  return UnbundleResult('${out.join('\n')}\n', [
    for (final f in red)
      if (bundled.containsKey(f)) f,
  ], problems);
}

/// Reads a per-file stream: what each file's tests did.
Map<String, FileState> fileStates(String text) {
  final suite = <int, String>{};
  final testFile = <int, String>{};
  final loading = <int>{};
  final state = <String, FileState>{};
  for (final e in _events(text, [])) {
    switch (e['type']) {
      case 'suite':
        final s = e['suite'] as Map<String, dynamic>;
        final path = relativeTestPath('${s['path']}');
        suite[s['id'] as int] = path;
        state.putIfAbsent(path, FileState.new);
      case 'testStart':
        final t = e['test'] as Map<String, dynamic>;
        final path = suite[t['suiteID']];
        if (path == null) continue;
        testFile[t['id'] as int] = path;
        if ('${t['name']}'.startsWith('loading ')) loading.add(t['id'] as int);
        state[path]!.started++;
      case 'testDone':
        final path = testFile[e['testID']];
        if (path == null) continue;
        final s = state[path]!;
        s.finished++;
        if (e['result'] == 'success') continue;
        if (loading.contains(e['testID'])) {
          s.loadFailed = true;
        } else {
          s.failed++;
        }
    }
  }
  return state;
}

class MergeResult {
  MergeResult(this.stream, this.leaks, {required this.keptGreen});
  final String stream;

  /// One line per leak: the file, and why it is one.
  final List<String> leaks;

  /// Every file kept from the bundled run was green.
  final bool keptGreen;
}

/// The kept files of [bundled] (the per-file stream [unbundle] wrote, or null
/// when it wrote none) joined with [rerun], the lone run of [rerunFiles].
MergeResult merge({
  required BundleManifest manifest,
  required String? bundled,
  required String rerun,
  required List<String> rerunFiles,
}) {
  final again = rerunFiles.toSet();
  final alone = fileStates(rerun);
  bool greenAlone(String f) => alone[f]?.green ?? false;
  if (bundled == null || again.length == manifest.files.length) {
    final allGreen = again.isNotEmpty && again.every(greenAlone);
    return MergeResult(rerun, [
      if (allGreen)
        'the bundled run of ${manifest.files.length} files: it could not be '
            'read or was red with no red file, and every file is green alone',
    ], keptGreen: true);
  }
  final before = fileStates(bundled);
  final bundleOf = manifest.bundleOf;
  final leaks = <String>[];
  for (final f in [...again]..sort()) {
    if (!greenAlone(f) || (before[f]?.green ?? false)) continue;
    final b = bundleOf[f];
    // A bundle that failed to load: the cause is a member's own compile
    // error unless every member loads alone.
    if (before[f]!.loadFailed &&
        b != null &&
        manifest.bundles[b]!.any(
          (m) => again.contains(m) && alone[m]?.loadFailed != false,
        )) {
      continue;
    }
    leaks.add(
      before[f]!.loadFailed
          ? '$f (its bundle $b failed to load; every member loads alone)'
          : '$f (red in bundle $b, green alone)',
    );
  }

  final problems = <String>[];
  final out = <String>[];
  final keptTests = <int>{};
  final keptSuites = <int>{};
  var keptGreen = true;
  var maxSuite = -1;
  var maxTest = 0;
  var offset = 0;
  for (final e in _events(bundled, problems)) {
    final t = e['time'];
    if (t is int && t > offset) offset = t;
    switch (e['type']) {
      case 'start':
        out.add(jsonEncode(e));
      case 'allSuites':
        out.add(jsonEncode({...e, 'count': manifest.files.length}));
      case 'suite':
        final s = e['suite'] as Map<String, dynamic>;
        final id = s['id'] as int;
        if (id > maxSuite) maxSuite = id;
        final path = relativeTestPath('${s['path']}');
        if (!again.contains(path)) {
          keptSuites.add(id);
          keptGreen = keptGreen && (before[path]?.green ?? false);
          out.add(jsonEncode(e));
        }
      case 'testStart':
        final test = e['test'] as Map<String, dynamic>;
        final id = test['id'] as int;
        if (id > maxTest) maxTest = id;
        if (keptSuites.contains(test['suiteID'])) {
          keptTests.add(id);
          out.add(jsonEncode(e));
        }
      case 'testDone' || 'print' || 'error':
        if (keptTests.contains(e['testID'])) out.add(jsonEncode(e));
    }
  }
  final suiteBase = maxSuite + 1;
  final testBase = maxTest + 1;
  int shift(Object? id, int base) => (id as int) + base;
  Object? later(Object? t) => t is int ? t + offset : t;
  for (final e in _events(rerun, problems)) {
    switch (e['type']) {
      case 'suite':
        final s = e['suite'] as Map<String, dynamic>;
        out.add(
          jsonEncode({
            ...e,
            'suite': {...s, 'id': shift(s['id'], suiteBase)},
            'time': later(e['time']),
          }),
        );
      case 'testStart':
        final t = e['test'] as Map<String, dynamic>;
        out.add(
          jsonEncode({
            ...e,
            'test': {
              ...t,
              'id': shift(t['id'], testBase),
              'suiteID': shift(t['suiteID'], suiteBase),
              'groupIDs': const <int>[],
            },
            'time': later(e['time']),
          }),
        );
      case 'testDone' || 'print' || 'error':
        if (e['testID'] == null) {
          out.add(jsonEncode({...e, 'time': later(e['time'])}));
        } else {
          out.add(
            jsonEncode({
              ...e,
              'testID': shift(e['testID'], testBase),
              'time': later(e['time']),
            }),
          );
        }
      case 'done':
        out.add(
          jsonEncode({
            ...e,
            'success': e['success'] == true && keptGreen,
            'time': later(e['time']),
          }),
        );
    }
  }
  return MergeResult('${out.join('\n')}\n', leaks, keptGreen: keptGreen);
}
