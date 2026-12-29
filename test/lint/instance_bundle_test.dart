// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The file that sets up a server is made by each build of the app and never committed: the repository holds a small fixed
// file in its place. What the build makes has to hold every migration and every server function, or a freshly created
// server would lack something the app relies on.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/instance/instance_bundle.dart';
import 'package:deskilo_asset_gzip/instance_bundle_transformer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/build_instance.dart';
import 'lint_sources.dart';

/// The bundle of this repository, as every build of the app makes it.
final _bundle = jsonDecode(utf8.decode(instanceBundleBytes(buildInstanceBundle('.')))) as Map<String, dynamic>;

void main() {
  test('the repository holds the small fixed file and nothing else', () {
    final text = File(InstanceBundle.assetPath).readAsStringSync();
    expect(isInstanceBundlePlaceholder(text), isTrue,
        reason: '${InstanceBundle.assetPath} is ${text.length} characters of something else. The file that sets up a '
            'server is made from supabase/ by each build of the app and is never committed. Put the small file back '
            'with: dart run tool/build_instance.dart');
  });

  test('the small fixed file is refused as a bundle', () {
    expect(() => parseInstanceBundle(instanceBundlePlaceholder), throwsA(isA<InstanceBundleUnusable>()));
  });

  test('the app and the build mean the same place', () {
    expect(instanceBundleAsset, InstanceBundle.assetPath);
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('    - path: ${InstanceBundle.assetPath}\n      transformers:\n        - package: deskilo_asset_gzip\n'),
        reason: 'without the step of the build the app would carry the small file');
  });

  test('the bundle holds every migration and every function', () {
    final schema = _bundle['schema'] as List;
    expect([for (final m in schema) (m as Map)['name']],
        [for (final f in sqlFiles('supabase/migrations')) f.uri.pathSegments.last]..sort());
    for (final m in schema) {
      final name = (m as Map)['name'] as String;
      expect(m['sql'] == File('supabase/migrations/$name').readAsStringSync(), isTrue, reason: name);
    }
    expect(() => checkInstanceSources('.', InstanceSourceList.of('.')), returnsNormally);
    final functions = _bundle['functions'] as List;
    expect(functions.map((f) => (f as Map)['slug']),
        containsAll(functionVerifyJwt.keys),
        reason: 'every function of the repository is in the bundle');
    for (final f in functions) {
      expect(functionVerifyJwt.containsKey((f as Map)['slug']), isTrue,
          reason: 'a new function must say whether it verifies the JWT');
    }
  });

  test('#1137 — every function carries the shared modules, path-named', () {
    final shared = filesWithExtension('supabase/functions/_shared', '.ts')
        .where((f) => !f.path.endsWith('_test.ts'))
        .map((f) => '_shared/${f.uri.pathSegments.last}')
        .toSet();
    expect(shared, isNotEmpty, reason: 'money.ts lives there');
    for (final f in _bundle['functions'] as List) {
      final slug = (f as Map)['slug'] as String;
      final names = (f['files'] as List).map((x) => (x as Map)['name']).toSet();
      expect(names, contains('$slug/index.ts'),
          reason: '$slug: the entrypoint is path-named under its slug');
      expect(names.containsAll(shared), isTrue,
          reason: '$slug must carry _shared/* or its imports fail on deploy');
    }
  });

  test('#3329 — nested modules reach the bundle and every relative import '
      'of a bundled file resolves inside it', () {
    final fixture = createTemporaryFixture('bundle_nested');
    final tmp = fixture.directory;
    addTearDown(() => tmp.deleteSync(recursive: true));
    void put(String path, String body) {
      File('${tmp.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync(body);
    }

    put('supabase/migrations/0001_x.sql', 'select 1;');
    put('supabase/functions/_shared/jurisdiction/fr/rules.ts', 'export {};');
    put('supabase/functions/_shared/money.ts',
        "import './jurisdiction/fr/rules.ts';");
    put('supabase/functions/demo/index.ts',
        "import './parts/deep/part.ts';\nimport '../_shared/money.ts';");
    put('supabase/functions/demo/parts/deep/part.ts', 'export {};');
    put('supabase/functions/demo/parts/deep/part_test.ts', 'export {};');

    final fn =
        (buildInstanceBundle(tmp.path)['functions'] as List).single as Map;
    final names = {for (final x in fn['files'] as List) (x as Map)['name']};
    expect(
        names,
        containsAll([
          'demo/index.ts',
          'demo/parts/deep/part.ts',
          '_shared/money.ts',
          '_shared/jurisdiction/fr/rules.ts',
        ]));
    expect(names, isNot(contains('demo/parts/deep/part_test.ts')));
    put('supabase/functions/_shared/money_test.ts', 'export {};');
    expect(
        [
          for (final x in (buildInstanceBundle(tmp.path)['functions'] as List)
              .cast<Map<String, Object?>>()
              .single['files'] as List)
            (x as Map)['name'] as String
        ],
        isNot(contains('_shared/money_test.ts')));
    expect(_unresolvedImports([fn]), isEmpty);
  });

  test('#3329 — the real bundle resolves every relative import too', () {
    expect(_unresolvedImports(_bundle['functions'] as List), isEmpty);
    for (final fn in _bundle['functions'] as List) {
      for (final x in (fn as Map)['files'] as List) {
        expect((x as Map)['name'] as String, isNot(endsWith('_test.ts')),
            reason: 'tests never deploy: ${fn['slug']}');
      }
    }
  });

  test('#1314 — every migration can run inside the one request that records '
      'it', () {
    final offenders = <String>[];
    for (final file in sqlFiles('supabase/migrations')) {
      final name = file.uri.pathSegments.last;
      // A comment may name what it forbids.
      final sql = file.readAsStringSync().split('\n').map((line) {
        final comment = line.indexOf('--');
        return comment < 0 ? line : line.substring(0, comment);
      }).join('\n');
      if (RegExp(r'^\s*(begin|commit|rollback)\s*;',
              multiLine: true, caseSensitive: false)
          .hasMatch(sql)) {
        offenders.add('$name: explicit transaction control');
      }
      if (RegExp(r'\bconcurrently\b', caseSensitive: false).hasMatch(sql)) {
        offenders.add('$name: CONCURRENTLY');
      }
      if (RegExp(r'alter\s+type\s+\S+\s+add\s+value', caseSensitive: false)
          .hasMatch(sql)) {
        offenders.add('$name: ALTER TYPE … ADD VALUE');
      }
    }
    expect(offenders, isEmpty,
        reason: 'the installer sends each migration together with its record '
            'in ONE request, which runs as one transaction '
            '(InstanceBuilder.recordedMigrationSql). A statement that cannot '
            'run inside a transaction needs its own request, recorded in a '
            'second one.');
  });
}

final _importRe = RegExp(
    r'''(?:import|export)\s+(?:[^'";]*?from\s+)?['"](\.[^'"]+)['"]''');

/// `slug: file -> import` for every relative import a bundled file makes
/// that no file of the same function's bundle answers.
List<String> _unresolvedImports(List<Object?> functions) {
  final missing = <String>[];
  for (final fn in functions) {
    final files = (fn as Map)['files'] as List;
    final names = {for (final x in files) (x as Map)['name']};
    for (final f in files) {
      final from = (f as Map)['name'] as String;
      for (final m in _importRe.allMatches(f['content'] as String)) {
        final parts = from.split('/')..removeLast();
        for (final seg in m.group(1)!.split('/')) {
          if (seg == '..') {
            parts.removeLast();
          } else if (seg != '.') {
            parts.add(seg);
          }
        }
        if (!names.contains(parts.join('/'))) {
          missing.add('${fn['slug']}: $from -> ${m.group(1)}');
        }
      }
    }
  }
  return missing;
}
