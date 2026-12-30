// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2600 C2 — the selection is a walk of the tree, not a list in the
// workflow; the shards partition it exactly; coverage merges as a union;
// and the producer commands write what the aggregate reads.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/quality_rows/lcov_merge.dart';
import '../../tool/quality_rows/selection.dart';
import '../../tool/quality_rows/shards.dart';
import '../../tool/test_inventory/inventory.dart';
import '../helpers/tool_process.dart';

String _event(Map<String, Object?> e) => jsonEncode(e);

String _stream(List<String> files) {
  final lines = <String>[
    _event({'type': 'start', 'protocolVersion': '0.1.1'}),
  ];
  for (var i = 0; i < files.length; i++) {
    lines
      ..add(
        _event({
          'type': 'suite',
          'suite': {'id': i, 'platform': 'vm', 'path': '/repo/${files[i]}'},
        }),
      )
      ..add(
        _event({
          'type': 'testStart',
          'test': {
            'id': i + 1,
            'name': 'case',
            'suiteID': i,
            'groupIDs': <int>[],
          },
        }),
      )
      ..add(
        _event({
          'type': 'testDone',
          'testID': i + 1,
          'result': 'success',
          'hidden': false,
          'skipped': false,
        }),
      );
  }
  lines.add(_event({'type': 'done', 'success': true}));
  return '${lines.join('\n')}\n';
}

ProcessResult _dart(List<String> args) =>
    runToolSync('tool/quality_shard.dart', args);

/// #3166 — every shard of the default plan.
const _allShards = [
  gateShard,
  gate2Shard,
  moneyShard,
  reservationsShard,
  money2Shard,
  workspaceShard,
  restShard,
  coreShard,
];

void main() {
  group('selection', () {
    test('the required set is exactly what a bare flutter test selects, and '
        'the root-suite family of the inventory agrees', () {
      final walked = requiredTestFiles();
      final inventory = [
        for (final f in testFiles())
          if (familyOf(f.path.replaceFirst(RegExp(r'^\./'), ''))?.name ==
              'root suite')
            f.path.replaceFirst(RegExp(r'^\./'), ''),
      ]..sort();
      expect(walked, isNotEmpty);
      expect(walked, inventory);
    });

    test('every required file of the real tree is in exactly one shard and '
        'the plan has no problem', () {
      final files = requiredTestFiles();
      final specs = defaultShards(files);
      final plan = ShardPlan(
        candidate: 'c',
        runId: '1',
        runAttempt: '1',
        shards: specs,
      );
      expect(plan.problems(required: files.toSet()), isEmpty);
      expect(specs.fold(0, (n, s) => n + s.files.length), files.length);
      expect(
        specs.every((s) => s.files.isNotEmpty),
        isTrue,
        reason: 'an empty shard is not declared, so it would fail closed',
      );
      expect(unsafeNames(files), isEmpty);
    });

    test('files land in the shard the rule names, including a directory that '
        'does not exist yet', () {
      expect(shardOf('test/lint/a_test.dart'), gateShard);
      expect(shardOf('test/brand_new_root/a_test.dart'), gateShard);
      expect(shardOf('test/helpers/x_test.dart'), gateShard);
      expect(shardOf('test/tool/a_test.dart'), gateShard);
      // #4252 — the UX walks are the second half of the gate.
      expect(shardOf('test/ux/a_test.dart'), gate2Shard);
      expect(shardOf('test/ux/sub/b_test.dart'), gate2Shard);
      expect(shardOf('test/ux_extra/a_test.dart'), gateShard);
      // Groups of UX files run beside the lighter shards, by path prefix; a
      // new one follows its prefix and every other walk stays in UX.
      expect(shardOf('test/ux/desk_guard_money_pages_test.dart'), moneyShard);
      expect(
        shardOf('test/ux/desk_guard_money_pages_99_test.dart'),
        moneyShard,
      );
      expect(
        shardOf('test/ux/desk_guard_rest_pages_7_test.dart'),
        reservationsShard,
      );
      expect(
        shardOf('test/ux/desk_guard_settings_pages_test.dart'),
        reservationsShard,
      );
      expect(shardOf('test/ux/desk_guard_more_pages_2_test.dart'), gate2Shard);
      expect(shardOf('test/ux/role_walk_new_test.dart'), gate2Shard);
      expect(shardOf('test/ux/demo_new_walk_test.dart'), gateShard);
      expect(shardOf('test/ux/nested_new_test.dart'), gateShard);
      expect(shardOf('test/ux/invoicing_new_test.dart'), gateShard);
      expect(shardOf('test/ux/billing_new_test.dart'), gateShard);
      // #3166 — money is split by the first character under it.
      expect(shardOf('test/features/money/a_test.dart'), moneyShard);
      expect(shardOf('test/features/money/domain/a_test.dart'), moneyShard);
      expect(shardOf('test/features/money/m_test.dart'), moneyShard);
      expect(shardOf('test/features/money/n_test.dart'), money2Shard);
      expect(shardOf('test/features/money/sub/z_test.dart'), money2Shard);
      expect(
        shardOf('test/features/reservations/a_test.dart'),
        reservationsShard,
      );
      expect(
        shardOf('test/features/workspace/domain/a_test.dart'),
        workspaceShard,
      );
      expect(shardOf('test/features/me/a_test.dart'), money2Shard);
      expect(shardOf('test/features/auth/a_test.dart'), money2Shard);
      for (final folder in ['sessions', 'stock']) {
        expect(
          shardOf('test/features/$folder/sub/new_test.dart'),
          reservationsShard,
        );
        expect(shardOf('test/features/${folder}_extra/a_test.dart'), restShard);
      }
      expect(shardOf('test/features/events/a_test.dart'), restShard);
      expect(shardOf('test/core/a_test.dart'), coreShard);
      expect(shardOf('test/core/demo/demo_g_test.dart'), coreShard);
      expect(shardOf('test/core/demo/demo_h_test.dart'), gateShard);
      expect(shardOf('test/core/demo/demo_l_test.dart'), gateShard);
      expect(shardOf('test/core/demo/demo_m_test.dart'), workspaceShard);
      expect(shardOf('test/core/demo/demo_r_test.dart'), workspaceShard);
      expect(shardOf('test/core/demo/demo_s_test.dart'), gateShard);
      expect(shardOf('test/core/demo/demo_stopped_test.dart'), gateShard);
      expect(shardOf('test/core/demo/demo_studio_a_test.dart'), coreShard);
      expect(shardOf('test/core/demo/demo_z_test.dart'), coreShard);
      expect(shardOf('test/core/demo/task_walks_test.dart'), coreShard);
      expect(shardOf('test/core/demo_extra/a_test.dart'), coreShard);
      expect(shardOf('test/app/a_test.dart'), coreShard);
      // The heaviest core folders run where there was room, by measured
      // weight: a11y and the shell in reservations, the desk measures in UX.
      expect(shardOf('test/a11y/a_test.dart'), reservationsShard);
      expect(
        shardOf('test/a11y/responsive_matrix_test.dart'),
        reservationsShard,
      );
      expect(
        shardOf('test/app/shell/desk_place_names_test.dart'),
        reservationsShard,
      );
      expect(shardOf('test/app/shell/sub/a_test.dart'), reservationsShard);
      expect(shardOf('test/app/desk_measures_test.dart'), gate2Shard);
      expect(shardOf('test/app/shell_extra/a_test.dart'), coreShard);
      // The calendar board runs beside the other features, by measured memory.
      expect(shardOf('test/app/calendar/a_test.dart'), restShard);
      expect(shardOf('test/core/ui/board/a_test.dart'), restShard);
      expect(shardOf('test/app/calendar_extra/a_test.dart'), coreShard);
      expect(shardOf('test/core/ui/a_test.dart'), coreShard);
      expect(shardOf('test/features/profile/a_test.dart'), coreShard);
      expect(shardOf('test/features/money_extra/a_test.dart'), restShard);
      expect(shardOf('test/features/mcp/a_test.dart'), restShard);
      expect(shardOf('test/features/a_test.dart'), restShard);
    });

    test('a walk of a temporary tree finds nested, unclassified and helper '
        'tests and ignores non-tests', () {
      final root = Directory.systemTemp.createTempSync('select');
      addTearDown(() => root.deleteSync(recursive: true));
      for (final p in [
        'test/lint/a_test.dart',
        'test/new_area/deep/b_test.dart',
        'test/helpers/not_a_suite.dart',
        'test/features/money/c_test.dart',
        'lib/ignored_test.dart',
      ]) {
        File('${root.path}/$p')
          ..createSync(recursive: true)
          ..writeAsStringSync('');
      }
      expect(requiredTestFiles(root: root.path), [
        'test/features/money/c_test.dart',
        'test/lint/a_test.dart',
        'test/new_area/deep/b_test.dart',
      ]);
    });

    test('names a shell would reinterpret are refused', () {
      expect(
        unsafeNames([
          'test/a b_test.dart',
          'test/\$x_test.dart',
          'test/ok_test.dart',
        ]),
        ['test/a b_test.dart', 'test/\$x_test.dart'],
      );
    });
  });

  group('lcov merge', () {
    const a =
        'SF:lib/a.dart\nDA:1,1\nDA:2,0\nLF:2\nLH:1\nend_of_record\n'
        'SF:lib/b.dart\nDA:5,2\nLF:1\nLH:1\nend_of_record\n';
    const b =
        'SF:./lib/a.dart\nDA:1,0\nDA:2,3\nDA:3,0\nLF:3\nLH:1\nend_of_record\n';

    test('a line covered by any run is covered; counts add; LF/LH are '
        'recomputed; output is sorted', () {
      expect(
        mergeLcov([b, a]),
        'SF:lib/a.dart\nDA:1,1\nDA:2,3\nDA:3,0\nLF:3\nLH:2\nend_of_record\n'
        'SF:lib/b.dart\nDA:5,2\nLF:1\nLH:1\nend_of_record\n',
      );
      expect(mergeLcov([a, b]), mergeLcov([b, a]));
    });

    test('path spellings are one file', () {
      final m = mergeLcov([
        'SF:/work/repo/lib/a.dart\nDA:1,1\nend_of_record\n',
        'SF:lib\\a.dart\nDA:1,1\nend_of_record\n',
        'SF:./lib/a.dart\nDA:1,1\nend_of_record\n',
      ], root: '/work/repo');
      expect(m, 'SF:lib/a.dart\nDA:1,3\nLF:1\nLH:1\nend_of_record\n');
    });

    test('malformed or empty input is no evidence', () {
      expect(() => mergeLcov([]), throwsA(isA<LcovFormatException>()));
      expect(() => mergeLcov(['']), throwsA(isA<LcovFormatException>()));
      expect(
        () => mergeLcov(['SF:lib/a.dart\nDA:1,1\n']),
        throwsA(isA<LcovFormatException>()),
        reason: 'cut before end_of_record',
      );
      expect(
        () => mergeLcov(['SF:lib/a.dart\nSF:lib/b.dart\nend_of_record\n']),
        throwsA(isA<LcovFormatException>()),
      );
      expect(
        () => mergeLcov(['DA:1,1\nend_of_record\n']),
        throwsA(isA<LcovFormatException>()),
      );
      expect(
        () => mergeLcov(['SF:lib/a.dart\nDA:x,1\nend_of_record\n']),
        throwsA(isA<LcovFormatException>()),
      );
      expect(
        () => mergeLcov([a, 'SF:lib/a.dart\nDA:1,1\n']),
        throwsA(isA<LcovFormatException>()),
      );
    });
  });

  group('the producer commands and the aggregate agree', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('shardcli'));
    tearDown(() => dir.deleteSync(recursive: true));

    const lcov = 'SF:lib/a.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record\n';

    ProcessResult envelope(
      String id, {
      int exit = 0,
      bool lcovFile = true,
      String? stream,
      String? scope,
    }) {
      final files = _dart(['select', '--shard', id]).stdout
          .toString()
          .trim()
          .split('\n');
      final d = Directory('${dir.path}/testshard-$id')
        ..createSync(recursive: true);
      File('${d.path}/tests.jsonl').writeAsStringSync(stream ?? _stream(files));
      if (lcovFile) File('${d.path}/lcov.info').writeAsStringSync(lcov);
      return _dart([
        'envelope',
        '--shard',
        id,
        '--exit-code',
        '$exit',
        '--stream',
        '${d.path}/tests.jsonl',
        if (lcovFile) ...['--lcov', '${d.path}/lcov.info'],
        '--candidate',
        'abc',
        '--run-id',
        '9',
        '--run-attempt',
        '1',
        '--profile',
        'p',
        '--sdk',
        's',
        '--out',
        '${d.path}/envelope.json',
        if (scope != null) ...['--scope', scope],
      ]);
    }

    ProcessResult plan({String? scope, String coverage = 'on'}) => _dart([
      'plan',
      '--coverage',
      coverage,
      if (scope != null) ...['--scope', scope],
      '--candidate',
      'abc',
      '--run-id',
      '9',
      '--run-attempt',
      '1',
      '--out',
      '${dir.path}/plan.json',
    ]);

    ProcessResult rows() => runToolSync('tool/quality_rows.dart', [
      '--plan',
      '${dir.path}/plan.json',
      '--shards',
      dir.path,
      '--manifest',
      '.github/quality-manifest.psv',
      '--out',
      '${dir.path}/tests.psv',
    ]);

    ProcessResult mergeCov() => _dart([
      'merge-lcov',
      '--plan',
      '${dir.path}/plan.json',
      '--shards',
      dir.path,
      '--out',
      '${dir.path}/merged.info',
    ]);

    test('every shard complete: the plan reads them, the rows are green for '
        'the suite, and the LCOV merges', () {
      for (final id in _allShards) {
        final r = envelope(id);
        expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      }
      expect(plan().exitCode, 0);
      final r = rows();
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(
        File('${dir.path}/tests.psv').readAsStringSync(),
        startsWith('Tests|success|'),
      );
      final m = mergeCov();
      expect(m.exitCode, 0, reason: '${m.stdout}${m.stderr}');
      expect(
        File('${dir.path}/merged.info').readAsStringSync(),
        contains('SF:lib/a.dart'),
      );
    });

    test(
      'a shard that never wrote its artifact fails the rows and the merge',
      () {
        _allShards.where((id) => id != restShard).forEach(envelope);
        expect(plan().exitCode, 0);
        expect(rows().exitCode, 1);
        final m = mergeCov();
        expect(m.exitCode, 1);
        expect(m.stderr, contains('[rest]'));
      },
    );

    test('a shard with no LCOV fails the merge although its tests passed', () {
      _allShards.where((id) => id != restShard).forEach(envelope);
      envelope(restShard, lcovFile: false);
      expect(plan().exitCode, 0);
      expect(mergeCov().exitCode, 1);
    });

    test('shards without LCOV: red under the default plan, green only under '
        'a plan that promised none (a train run)', () {
      for (final id in _allShards) {
        envelope(id, lcovFile: false);
      }
      expect(plan().exitCode, 0);
      expect(rows().exitCode, 1, reason: 'the default plan requires coverage');
      final off = _dart([
        'plan',
        '--coverage',
        'off',
        '--candidate',
        'abc',
        '--run-id',
        '9',
        '--run-attempt',
        '1',
        '--out',
        '${dir.path}/plan.json',
      ]);
      expect(off.exitCode, 0);
      final r = rows();
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    });

    test('a stream edited after the envelope was written fails the shard', () {
      for (final id in _allShards) {
        envelope(id);
      }
      File('${dir.path}/testshard-rest/tests.jsonl').writeAsStringSync('\n');
      expect(plan().exitCode, 0);
      expect(rows().exitCode, 1);
    });

    test('a candidate other than the plan\'s fails every shard', () {
      for (final id in _allShards) {
        envelope(id);
      }
      final r = _dart([
        'plan',
        '--candidate',
        'other',
        '--run-id',
        '9',
        '--run-attempt',
        '1',
        '--out',
        '${dir.path}/plan.json',
      ]);
      expect(r.exitCode, 0);
      expect(rows().exitCode, 1);
    });

    test('a scoped run: the shards the scope leaves out record skippedByScope, '
        'the scoped plan accepts them and the rows stay readable', () {
      const scope = 'money,rest';
      for (final id in _allShards) {
        final inScope = _dart(['in-scope', '--shard', id, '--scope', scope]);
        expect(inScope.exitCode, 0, reason: '${inScope.stderr}');
        final runs = const {gateShard, moneyShard, restShard}.contains(id);
        expect('${inScope.stdout}'.trim(), 'run=$runs', reason: id);
        // A skipped shard's job runs no tests: no stream, exit file missing.
        final r = runs
            ? envelope(id, lcovFile: false, scope: scope)
            : envelope(id, exit: 1, lcovFile: false, scope: scope, stream: '');
        expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      }
      final skipped = jsonDecode(
        File('${dir.path}/testshard-core/envelope.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(skipped['skippedByScope'], isTrue);
      expect(skipped['exitCode'], 0);
      expect(skipped['streamSha256'], isNull);

      expect(plan(scope: scope, coverage: 'off').exitCode, 0);
      final r = rows();
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      final psv = File('${dir.path}/tests.psv').readAsStringSync();
      expect(psv, startsWith('Tests|success|'));
      expect(psv, contains('core: skipped by scope'));

      // The same envelopes against a full plan: every skipped shard is red.
      expect(plan(coverage: 'off').exitCode, 0);
      expect(rows().exitCode, 1);
    });

    test('an unknown scope id fails in-scope, envelope and plan', () {
      expect(
        _dart(['in-scope', '--shard', 'money', '--scope', 'money,web'])
            .exitCode,
        1,
      );
      expect(plan(scope: 'nonsense').exitCode, 1);
      expect(envelope(restShard, scope: 'nonsense').exitCode, 1);
      expect(
        _dart(['in-scope', '--shard', 'nope', '--scope', 'full']).exitCode,
        1,
      );
    });

    test('usage errors exit 2', () {
      expect(_dart([]).exitCode, 2);
      expect(_dart(['select']).exitCode, 2);
      expect(_dart(['envelope', '--shard', 'gate']).exitCode, 2);
      expect(_dart(['select', '--shard', 'nope']).exitCode, 1);
      expect(_dart(['in-scope']).exitCode, 2);
    });
  });
}
