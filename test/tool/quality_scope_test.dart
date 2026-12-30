// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A queue run may be scoped to the shards its change touches: the scope's
// spelling (tool/quality_rows/scope.dart), the mapping from changed paths to
// shards (tool/quality_rows/scope_map.dart), the classifier honouring a scope
// that leaves the database out, and the calculator's fail-safe CLI.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/ci_classify/classify.dart';
import '../../tool/quality_rows/scope.dart';
import '../../tool/quality_rows/scope_map.dart';
import '../helpers/tool_process.dart';

/// A small tree: two money tests, one rest test, one core test, a helper,
/// and lib files importing each other.
final _index = RepoIndex.fromSources({
  'lib/features/money/a.dart': "import 'b.dart';\n",
  'lib/features/money/b.dart': '',
  'lib/features/rooms/r.dart':
      "import 'package:deskilo/features/money/b.dart';\n",
  'lib/app/shell.dart': "export '../features/rooms/r.dart';\n",
  'test/features/money/a_test.dart':
      "import 'package:deskilo/features/money/a.dart';\n",
  'test/features/money/x_test.dart': '',
  'test/features/rooms/r_test.dart':
      "import 'package:deskilo/features/rooms/r.dart';\n"
      "import '../../helpers/fake.dart';\n",
  'test/helpers/fake.dart': "final f = File('supabase/migrations/1_a.sql');\n",
  'test/core/shell_test.dart': "import 'package:deskilo/app/shell.dart' if (dart.library.html) 'x.dart';\n",
  'test/features/workspace/docs_test.dart':
      "final g = File(\"docs/guide/en/a.md\");\n",
  'test/features/workspace/goldens_test.dart': '',
});

/// Every test shard and no database job: what a change that can reach every test
/// runs when the classifier asks for neither of them.
final _everyShard = scopeShardIds.join(',');

String _scope(List<String> paths, {Set<String> server = const {}}) =>
    scopeFor(paths, _index, serverJobs: server).scope.text;

void main() {
  group('QualityScope.parse', () {
    test('full, empty and a list that names everything are the full run', () {
      expect(QualityScope.parse(null).isFull, isTrue);
      expect(QualityScope.parse('').isFull, isTrue);
      expect(QualityScope.parse(' full ').isFull, isTrue);
      expect(QualityScope.parse('money,full').isFull, isTrue);
      expect(
        QualityScope.parse([...scopeShardIds, ...serverScopeIds].join(','))
            .isFull,
        isTrue,
      );
      for (final missing in serverScopeIds) {
        final rest = [
          for (final id in [...scopeShardIds, ...serverScopeIds])
            if (id != missing) id,
        ];
        expect(QualityScope.parse(rest.join(',')).isFull, isFalse);
      }
    });

    test('a list always includes the gate shard and spells canonically', () {
      final s = QualityScope.parse('topology, rest , money,database');
      expect(s.text, 'gate,money,rest,database,topology');
      expect(s.includes('gate'), isTrue);
      expect(s.includes('core'), isFalse);
      expect(s.includes(databaseScope), isTrue);
      expect(QualityScope.parse('rest,topology').text, 'gate,rest,topology');
    });

    test('an unknown id is refused, never silently skipped', () {
      expect(() => QualityScope.parse('money,browser'), throwsFormatException);
    });
  });

  group('scopeFor maps changed paths to shards', () {
    final cases = <String, (List<String>, String)>{
      'a test file selects its own shard': (
        ['test/features/money/a_test.dart'],
        'gate,money',
      ),
      'a money test named n-z runs in money2, by the plan\'s rule': (
        ['test/features/money/x_test.dart'],
        'gate,money2',
      ),
      'a deleted test file still selects its shard by rule': (
        ['test/features/stock/gone_test.dart'],
        'gate,reservations',
      ),
      'role walks and session tests select their new shards together': (
        ['test/ux/role_walk_new_test.dart', 'test/features/sessions/x_test.dart'],
        'gate,gate2,reservations',
      ),
      'a lib file selects the tests that import it transitively': (
        ['lib/features/money/b.dart'],
        'gate,money,rest,core',
      ),
      'a lib file only its own test imports': (
        ['lib/features/money/a.dart'],
        'gate,money',
      ),
      'a test helper selects the tests that import it': (
        ['test/helpers/fake.dart'],
        'gate,rest',
      ),
      'a supabase file selects the tests that read it': (
        ['supabase/migrations/2_b.sql'],
        'gate,rest',
      ),
      'a docs file selects its readers (the gate runs the doc lints)': (
        ['docs/guide/en/b.md'],
        'gate,workspace',
      ),
      'a path nobody reads runs the gate only': (['README.md'], 'gate'),
      'a golden selects the tests of its folder': (
        ['test/features/workspace/goldens/a.png'],
        'gate,workspace',
      ),
      'a test fixture nobody reads is full': (
        ['test/nowhere/data.json'],
        'full',
      ),
      'lib/core runs every shard': (['lib/core/x.dart'], _everyShard),
      'lib/l10n runs every shard': (['lib/l10n/app_en.arb'], _everyShard),
      'a non-Dart lib file runs every shard': (
        ['lib/features/money/a.json'],
        _everyShard,
      ),
      'pubspec runs every shard': (['pubspec.lock'], _everyShard),
      'a tool runs every shard': (['tool/build_arb.dart'], _everyShard),
      'a script runs every shard': (['scripts/build_web.sh'], _everyShard),
      'a workflow is full': (['.github/workflows/quality.yml'], 'full'),
      'analysis options run every shard': (
        ['analysis_options.yaml'],
        _everyShard,
      ),
      'the test config runs every shard': (
        ['test/flutter_test_config.dart'],
        _everyShard,
      ),
      'an asset runs every shard': (['assets/help/en.md'], _everyShard),
      'a package runs every shard': (
        ['packages/deskilo_push/lib/a.dart'],
        _everyShard,
      ),
      'one wide path among narrow ones runs every shard': (
        ['test/features/money/x_test.dart', 'lib/core/y.dart'],
        _everyShard,
      ),
      'no change at all is full': (<String>[], 'full'),
      // The CI machinery: a change that could narrow its own scope.
      'the scope calculator is full': (['tool/quality_scope.dart'], 'full'),
      'the scope map is full': (['tool/quality_rows/scope_map.dart'], 'full'),
      'the shard tool is full': (['tool/quality_shard.dart'], 'full'),
      'the shard runner is full': (['scripts/test_shard_run.sh'], 'full'),
      'the report gate is full': (['scripts/quality_report.sh'], 'full'),
      'a composite action is full': (
        ['.github/actions/classify-change/action.yml'],
        'full',
      ),
      'the quality manifest is full': (
        ['.github/quality-manifest.psv'],
        'full',
      ),
      'machinery after a wide path is still full': (
        ['lib/core/y.dart', '.github/workflows/quality.yml'],
        'full',
      ),
      'machinery among narrow paths is full': (
        ['test/features/money/a_test.dart', 'tool/quality_rows/scope.dart'],
        'full',
      ),
    };
    for (final MapEntry(key: name, value: (paths, want)) in cases.entries) {
      test(name, () => expect(_scope(paths), want));
    }

    test('every CI-machinery path is full for that reason first', () {
      for (final m in ciMachinery) {
        final path = m.endsWith('/') || m.endsWith('_') ? '${m}x' : m;
        expect(fullReason(path), contains('CI machinery'), reason: path);
      }
    });

    test('each group of database jobs joins when the classifier requires '
        'it', () {
      const narrow = ['test/features/money/a_test.dart'];
      expect(_scope(narrow, server: {databaseScope}), 'gate,money,database');
      expect(_scope(narrow, server: {topologyScope}), 'gate,money,topology');
      expect(
        _scope(['lib/core/x.dart'], server: {topologyScope}),
        '$_everyShard,topology',
      );
      expect(
        _scope(['lib/core/x.dart'], server: {...serverScopeIds}),
        'full',
        reason: 'every shard and every database job is the full run',
      );
    });
  });

  group('resolveUri', () {
    test('package, relative and foreign URIs', () {
      expect(
        resolveUri('test/a/b_test.dart', 'package:deskilo/x/y.dart'),
        'lib/x/y.dart',
      );
      expect(
        resolveUri('test/a/b_test.dart', '../helpers/h.dart'),
        'test/helpers/h.dart',
      );
      expect(resolveUri('lib/a.dart', 'package:riverpod/r.dart'), isNull);
      expect(resolveUri('lib/a.dart', 'dart:io'), isNull);
    });
  });

  group('the classifier follows a scope only on a dispatched run', () {
    const required = [
      Verdict('database', true, 'x'),
      Verdict('topology', true, 'x'),
      Verdict('web', true, 'y'),
    ];
    Map<String, bool> by(List<Verdict> v) => {
      for (final e in v) e.discipline: e.required,
    };

    test('a scope without the database stands it down on a dispatch', () {
      final v = by(
        applyScope(required, event: 'workflow_dispatch', scope: 'gate,money'),
      );
      expect(v, {'database': false, 'topology': false, 'web': true});
    });

    test('a scope with one group of database jobs stands the other down', () {
      Map<String, bool> under(String scope) =>
          by(applyScope(required, event: 'workflow_dispatch', scope: scope));
      expect(under('gate,topology'), {
        'database': false,
        'topology': true,
        'web': true,
      });
      expect(under('gate,database'), {
        'database': true,
        'topology': false,
        'web': true,
      });
    });

    test('a full scope, a scope with the database, another event or an '
        'unreadable scope keep it required', () {
      for (final (event, scope) in const [
        ('workflow_dispatch', 'full'),
        ('workflow_dispatch', null),
        ('workflow_dispatch', 'money,database'),
        ('workflow_dispatch', 'money,nonsense'),
        ('pull_request', 'gate,money'),
        ('push', 'gate'),
      ]) {
        expect(
          by(applyScope(required, event: event, scope: scope))['database'],
          isTrue,
          reason: '$event $scope',
        );
      }
    });
  });

  group('the calculator CLI', () {
    test('usage errors exit 2', () {
      expect(runToolSync('tool/quality_scope.dart', const []).exitCode, 2);
      expect(
        runToolSync('tool/quality_scope.dart', const ['--base', 'x']).exitCode,
        2,
      );
    });

    test('a head that is not checked out prints full and exits 0', () {
      final r = runToolSync('tool/quality_scope.dart', const [
        '--base',
        'HEAD',
        '--head',
        'no-such-ref-for-quality-scope',
      ]);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      expect('${r.stdout}'.trim(), 'full');
    });

    test(
      'the same commit as base and head runs full (nothing proves less)',
      () {
        final r = runToolSync('tool/quality_scope.dart', const [
          '--base',
          'HEAD',
          '--head',
          'HEAD',
        ]);
        expect(r.exitCode, 0, reason: '${r.stderr}');
        expect('${r.stdout}'.trim(), 'full');
      },
    );

    test('--root names the head checkout: run from elsewhere, it reads the '
        'head, not its own directory', () {
      final elsewhere = Directory.systemTemp.createTempSync('quality-scope');
      addTearDown(() => elsewhere.deleteSync(recursive: true));
      final root = Directory.current.path;
      final r = runToolSync('tool/quality_scope.dart', [
        '--base',
        'HEAD',
        '--head',
        'HEAD',
        '--root',
        root,
      ], workingDirectory: elsewhere.path);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      expect('${r.stdout}'.trim().split('\n').last, 'full');
      expect('${r.stderr}', contains('no changed path'));
    });

    test('the calculator imports no package: a bare `dart <file>` works in a '
        'checkout with no resolved packages', () {
      final seen = <String>{};
      final queue = ['tool/quality_scope.dart'];
      final directive = RegExp(
        r"""^(?:import|export)\s+'([^']+)'""",
        multiLine: true,
      );
      while (queue.isNotEmpty) {
        final file = queue.removeLast();
        if (!seen.add(file)) continue;
        for (final m in directive.allMatches(File(file).readAsStringSync())) {
          final uri = m.group(1)!;
          expect(
            uri,
            isNot(startsWith('package:')),
            reason: '$file imports $uri',
          );
          if (uri.startsWith('dart:')) continue;
          queue.add(
            File(file).parent.uri
                .resolve(uri)
                .toFilePath()
                .replaceFirst('${Directory.current.path}/', ''),
          );
        }
      }
      expect(seen, contains('tool/quality_rows/shard_of.dart'));
    });

    test('the real tree indexes: a feature test file maps to its shard', () {
      final sources = <String, String>{
        for (final f
            in Directory('test/features/money')
                .listSync(recursive: true)
                .whereType<File>()
                .where((f) => f.path.endsWith('.dart')))
          f.path: f.readAsStringSync(),
      };
      final index = RepoIndex.fromSources(sources);
      final first = index.testFiles.firstWhere(
        (f) => f.startsWith('test/features/money/a'),
        orElse: () => index.testFiles.first,
      );
      final s = scopeFor([first], index, serverJobs: const {}).scope;
      expect(s.isFull, isFalse);
      expect(s.includes('gate'), isTrue);
    });
  });
}
