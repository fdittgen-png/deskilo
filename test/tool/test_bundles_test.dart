// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Bundled test entrypoints: which files may share an isolate, how a bundled
// stream maps back to one suite per file (so the rows, the envelope's
// exactly-once check and the timings read it unchanged), which files run
// again alone after a red bundled run, and when a red is a BUNDLE LEAK.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/quality_rows/rows.dart';
import '../../tool/test_bundles/scan.dart';
import '../../tool/test_bundles/stream.dart';
import '../helpers/tool_process.dart';

const _a = 'test/features/x/a_test.dart';
const _b = 'test/features/x/b_test.dart';
const _c = 'test/features/x/c_test.dart';
const _bundle = 'build/test_bundles/rest_0.dart';

final _manifest = BundleManifest(
  bundles: {
    _bundle: [_a, _b],
  },
  files: [_a, _b, _c],
);

/// A bundled run: [_a] and [_b] in [_bundle], [_c] alone. [failA] fails a
/// test of a; [loadFails] fails the bundle's load; [cut] drops `done`.
String _bundled({
  bool failA = false,
  bool loadFails = false,
  bool failC = false,
  bool cut = false,
}) {
  var t = 0;
  final lines = <Map<String, Object?>>[
    {'type': 'start', 'time': t},
    {'type': 'allSuites', 'count': 2, 'time': t},
    {
      'type': 'suite',
      'suite': {'id': 0, 'platform': 'vm', 'path': '/repo/$_bundle'},
      // An entrypoint outside test/: matched by its manifest path.
      'time': t,
    },
    {
      'type': 'suite',
      'suite': {'id': 1, 'platform': 'vm', 'path': '/repo/$_c'},
      'time': t,
    },
  ];
  void test(
    int id,
    int suite,
    String name,
    List<int> groups,
    String result, {
    bool hidden = false,
  }) {
    lines
      ..add({
        'type': 'testStart',
        'test': {'id': id, 'name': name, 'suiteID': suite, 'groupIDs': groups},
        'time': t += 10,
      })
      ..add({
        'type': 'testDone',
        'testID': id,
        'result': result,
        'skipped': false,
        'hidden': hidden,
        'time': t += 10,
      });
  }

  test(
    1,
    0,
    'loading /repo/$_bundle',
    [],
    loadFails ? 'error' : 'success',
    hidden: !loadFails,
  );
  test(2, 1, 'loading /repo/$_c', [], 'success', hidden: true);
  if (!loadFails) {
    lines
      ..add({
        'type': 'group',
        'group': {'id': 10, 'suiteID': 0, 'parentID': null, 'name': ''},
      })
      ..add({
        'type': 'group',
        'group': {'id': 11, 'suiteID': 0, 'parentID': 10, 'name': _a},
      })
      ..add({
        'type': 'group',
        'group': {'id': 12, 'suiteID': 0, 'parentID': 11, 'name': '$_a inner'},
      })
      ..add({
        'type': 'group',
        'group': {'id': 13, 'suiteID': 0, 'parentID': 10, 'name': _b},
      });
    test(3, 0, '$_a inner works', [10, 11, 12], failA ? 'failure' : 'success');
    test(4, 0, '$_b works', [10, 13], 'success');
  }
  test(5, 1, 'c works', [], failC ? 'failure' : 'success');
  if (!cut) {
    lines.add({
      'type': 'done',
      'success': !(failA || loadFails || failC),
      'time': t += 10,
    });
  }
  return '${lines.map(jsonEncode).join('\n')}\n';
}

/// A lone run of [files], each green unless named in [red].
String _alone(List<String> files, {Set<String> red = const {}}) {
  final lines = <Map<String, Object?>>[
    {'type': 'start', 'time': 0},
  ];
  var id = 0;
  for (final (i, f) in files.indexed) {
    lines
      ..add({
        'type': 'suite',
        'suite': {'id': i, 'platform': 'vm', 'path': f},
        'time': 1,
      })
      ..add({
        'type': 'testStart',
        'test': {'id': ++id, 'name': 'case', 'suiteID': i, 'groupIDs': <int>[]},
        'time': 2,
      })
      ..add({
        'type': 'testDone',
        'testID': id,
        'result': red.contains(f) ? 'failure' : 'success',
        'hidden': false,
        'skipped': false,
        'time': 3,
      });
  }
  lines.add({'type': 'done', 'success': red.isEmpty, 'time': 4});
  return '${lines.map(jsonEncode).join('\n')}\n';
}

void main() {
  group('the scan leaves a file alone when sharing could change it', () {
    String? why(String source, {String path = _a}) =>
        unbundleableReason(path, source, configDirs: ['test/browser']);

    test('a plain file is bundled', () {
      expect(why("void main() {\n  test('x', () {});\n}\n"), isNull);
      expect(why('void main() => runPart(1);\n'), isNull);
    });

    test('each global or scoping construct keeps the file alone', () {
      const main = 'void main() {}\n';
      expect(why("@TestOn('vm')\nlibrary;\n$main"), contains('@TestOn'));
      expect(why("${main}x(tags: ['slow'])"), contains('tags'));
      expect(
        why('${main}HttpOverrides.global = o;'),
        contains('HttpOverrides'),
      );
      expect(
        why('${main}LeakTesting.enable();'),
        contains('leak tracking'),
      );
      expect(
        why('${main}s = await HttpServer.bind(a, 0);'),
        contains('real HTTP'),
      );
      expect(
        why('${main}LiveTestWidgetsFlutterBinding();'),
        contains('binding'),
      );
      expect(why('${main}matchesGoldenFile("a.png")'), contains('goldens'));
      expect(why('${main}tz.initializeTimeZones();'), contains('time-zone'));
      expect(why('${main}setUpAll(loadRealFonts);'), contains('real fonts'));
      expect(why("${main}await FontLoader('Roboto').load();"), contains('real fonts'));
      expect(
        why('${main}setUpAll(() => loadSheetFonts(always: true));'),
        contains('real fonts'),
      );
      expect(why('${main}setUpAll(loadSheetFonts);'), isNull);
      expect(why('void main() async {}\n'), contains('main'));
      expect(why('Future<void> main() async {}\n'), contains('main'));
      expect(
        why(
          'void main() {\n  setUpAll(() {\n    Foo.instance.rate = 0;\n  });\n}\n',
        ),
        contains('Foo.instance.rate'),
      );
      expect(
        why(main, path: 'test/browser/x_test.dart'),
        contains('flutter_test_config'),
      );
    });

    test('a local assignment in setUpAll is not a global', () {
      expect(
        why('void main() {\n  setUpAll(() {\n    repo = Fake();\n  });\n}\n'),
        isNull,
      );
    });
  });

  test('chunks are contiguous, cover every file once and never exceed the '
      'count', () {
    final files = [for (var i = 0; i < 23; i++) 'test/f${i}_test.dart'];
    final chunks = chunk(files, 8, (f) => f.length);
    expect(chunks.length, 8);
    expect(chunks.expand((c) => c).toList(), files);
    expect(chunk(files.take(3).toList(), 8, (_) => 1).length, 3);
  });

  test('an entrypoint imports each file relative to itself and groups it by '
      'its path', () {
    final source = bundleSource(_bundle, [_a, _b]);
    expect(source, contains("import '../../$_a' as t0;"));
    expect(source, contains('void main() {'));
    // the state a file may leave behind is put back after it, and named as that file's
    expect(source, contains('tearDownAll(() => _putBack(file));'));
    expect(source, contains('WorkspaceTime.reset();'));
    expect(source, contains('SharedPreferencesStorePlatform.instance = _prefsAtStart;'));
    // a time-zone database left smaller than the complete one is named and loaded complete again
    expect(source, contains('..._timeZonesLeft(),'));
    expect(source, contains("import 'package:timezone/data/latest_all.dart' as tzdata;"));
    final configured = bundleSource(_bundle, [
      _a,
    ], config: 'test/flutter_test_config.dart');
    expect(
      configured,
      contains("import '../../test/flutter_test_config.dart' as config;"),
    );
    expect(configured, contains('main() => config.testExecutable(() {'));
    expect(source, contains("group('$_a', () => _alone('$_a', t0.main));"));
    expect(source, contains('runWithHttpOverrides'));
    expect(source, contains("group('$_b', () => _alone('$_b', t1.main));"));
  });

  group('unbundle', () {
    test('a green bundled run reads as one suite per file, names without '
        'the path, nothing to rerun', () {
      final r = unbundle(_manifest, _bundled(), 0);
      expect(r.rerun, isEmpty);
      final run = readRun(r.stream!);
      expect(run.violations, isEmpty);
      expect(run.suites.keys.toSet(), {_a, _b, _c});
      expect(run.testsRun, 3);
      expect(r.stream, contains('"inner works"'));
      expect(r.stream, isNot(contains('"$_a inner works"')));
    });

    test('a red bundled file is rerun alone; a red lone file is not', () {
      expect(unbundle(_manifest, _bundled(failA: true), 1).rerun, [_a]);
      final lone = unbundle(_manifest, _bundled(failC: true), 1);
      expect(lone.rerun, isEmpty, reason: 'its first run was alone');
      expect(readRun(lone.stream!).testsFailed, 1);
    });

    test('a bundle that failed to load reruns every member, each a load '
        'failure in the stream', () {
      final r = unbundle(_manifest, _bundled(loadFails: true), 1);
      expect(r.rerun, [_a, _b]);
      final run = readRun(r.stream!);
      expect(run.suites[_a]!.loadError, isTrue);
      expect(run.suites[_b]!.loadError, isTrue);
    });

    test('a stream cut short, or red with no red file, reruns the shard', () {
      final cut = unbundle(_manifest, _bundled(cut: true), 1);
      expect(cut.stream, isNull);
      expect(cut.rerun, [_a, _b, _c]);
      expect(unbundle(_manifest, _bundled(), 1).rerun, [_a, _b, _c]);
      expect(unbundle(_manifest, null, 0).rerun, [_a, _b, _c]);
    });
  });

  group('merge', () {
    test('red bundled, green alone: a BUNDLE LEAK, and the verdict is the '
        'lone run', () {
      final first = unbundle(_manifest, _bundled(failA: true), 1);
      final m = merge(
        manifest: _manifest,
        bundled: first.stream,
        rerun: _alone([_a]),
        rerunFiles: first.rerun,
      );
      expect(m.leaks.single, startsWith(_a));
      final run = readRun(m.stream);
      expect(run.violations, isEmpty);
      expect(run.success, isTrue);
      expect(run.suites.keys.toSet(), {_a, _b, _c});
      expect(run.testsFailed, 0);
    });

    test('red alone too: a failure of the change, no leak', () {
      final first = unbundle(_manifest, _bundled(failA: true), 1);
      final m = merge(
        manifest: _manifest,
        bundled: first.stream,
        rerun: _alone([_a], red: {_a}),
        rerunFiles: first.rerun,
      );
      expect(m.leaks, isEmpty);
      expect(readRun(m.stream).success, isFalse);
    });

    test('a bundle that failed to load because one member does not compile: '
        'no leak for the others', () {
      final first = unbundle(_manifest, _bundled(loadFails: true), 1);
      final lone = _alone([_a, _b]).replaceFirst(
        '"name":"case","suiteID":0',
        '"name":"loading $_a","suiteID":0',
      );
      final broken = lone.replaceFirst(
        '"result":"success"',
        '"result":"error"',
      );
      final m = merge(
        manifest: _manifest,
        bundled: first.stream,
        rerun: broken,
        rerunFiles: first.rerun,
      );
      expect(m.leaks, isEmpty);
    });

    test('a lone file red the first time keeps the verdict red', () {
      final first = unbundle(_manifest, _bundled(failA: true, failC: true), 1);
      final m = merge(
        manifest: _manifest,
        bundled: first.stream,
        rerun: _alone([_a]),
        rerunFiles: first.rerun,
      );
      expect(m.keptGreen, isFalse);
      expect(readRun(m.stream).success, isFalse);
    });
  });

  test('the CLI writes entrypoints, a manifest and the run arguments, and '
      'names each file left alone', () {
    final dir = Directory.systemTemp.createTempSync('bundles');
    addTearDown(() => dir.deleteSync(recursive: true));
    final files = File('${dir.path}/files.txt')
      ..writeAsStringSync(
        'test/tool/quality_rows_test.dart\n'
        'test/tool/quality_report_test.dart\n'
        'test/tool/quality_shard_test.dart\n'
        'test/browser/deployment_base_web_test.dart\n',
      );
    final out = 'build/test_bundles_cli_${pid}_check';
    addTearDown(() {
      final d = Directory(out);
      if (d.existsSync()) d.deleteSync(recursive: true);
    });
    final r = runToolSync('tool/test_bundles.dart', [
      'generate',
      '--files',
      files.path,
      '--shard',
      'gate',
      '--bundles',
      '1',
      '--dir',
      out,
      '--manifest',
      '${dir.path}/m.json',
      '--args',
      '${dir.path}/args.txt',
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect('${r.stdout}', contains('alone: test/browser/'));
    final manifest = BundleManifest.fromJson(
      jsonDecode(File('${dir.path}/m.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    expect(manifest.files.length, 4);
    expect(manifest.bundles.values.single.length, 3);
    expect(File('${dir.path}/args.txt').readAsLinesSync(), [
      '$out/gate_0.dart',
      'test/browser/deployment_base_web_test.dart',
    ]);
  });
}
