// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The step inside every build of the app: it makes the packed file from the sources and names them all, and it ends the
// build when the sources cannot give a file this app can use.
import 'dart:io';

import 'package:deskilo_asset_gzip/deskilo_asset_gzip.dart';
import 'package:deskilo_asset_gzip/instance_bundle_source.dart';
import 'package:deskilo_asset_gzip/instance_bundle_transformer.dart';
import 'package:test/test.dart';

import 'made_up_repository.dart';

/// Runs the step on [files] and returns the repository; the packed file is out.json in it.
String _transform(Map<String, String> files) {
  final root = madeUpRepository(files);
  transformInstanceBundle(root: root, input: '$root/$instanceBundleAsset', output: '$root/out.json');
  return root;
}

/// Matches a build that ends with a sentence that holds every one of [parts].
Matcher _endsWith(List<String> parts) =>
    throwsA(isA<InstanceBundleProblem>().having((p) => '$p', 'message', allOf([for (final p in parts) contains(p)])));

/// [completeSources] without the paths that begin with [prefix].
Map<String, String> _without(String prefix) => {
  for (final f in completeSources.entries)
    if (!f.key.startsWith(prefix)) f.key: f.value,
};

void main() {
  test('the packed file holds what the sources give', () {
    final root = _transform(completeSources);
    expect(
      File('$root/out.json').readAsBytesSync(),
      gzipDeterministic(instanceBundleBytes(buildInstanceBundle(root))),
    );
  });

  test('a small file with the line ends of Windows is the small file', () {
    _transform({...completeSources, instanceBundleAsset: instanceBundlePlaceholder.replaceAll('\n', '\r\n')});
  });

  test('every file and every folder the result depends on is named', () {
    final root = _transform({...completeSources, 'supabase/functions/pay/deep/part.ts': 'export {};\n'});
    final escaped = root.replaceAll(' ', r'\ ');
    final [output, inputs] = File('$root/out.json.d').readAsStringSync().split(': ');
    expect(output, '$escaped/out.json');
    expect(inputs.split(RegExp(r'(?<!\\) ')), [
      '$escaped/supabase/functions/pay/deep/part.ts',
      '$escaped/supabase/functions/pay/index.ts',
      '$escaped/supabase/migrations/0001_first.sql',
      '$escaped/supabase/migrations/0002_second.sql',
      '$escaped/lib/core/instance/schema_compatibility.dart',
      '$escaped/supabase/functions',
      '$escaped/supabase/functions/pay',
      '$escaped/supabase/functions/pay/deep',
      '$escaped/supabase/migrations',
    ]);
  });

  test('the list of dependencies is written with "/" for a path of Windows', () {
    expect(depfileOf(r'C:\out put\x', [r'C:\a\b']), r'C:/out\ put/x: C:/a/b');
  });

  test('without migrations there is no app', () {
    expect(() => _transform(_without('supabase/migrations')), _endsWith(['supabase/migrations', 'complete checkout']));
    expect(
      () => _transform({..._without('supabase/migrations'), 'supabase/migrations/readme.md': 'x'}),
      _endsWith(['holds no migration']),
    );
  });

  test('without server functions there is no app', () {
    expect(() => _transform(_without('supabase/functions')), _endsWith(['supabase/functions', 'complete checkout']));
    expect(
      () => _transform({..._without('supabase/functions'), 'supabase/functions/_shared/money.ts': 'x'}),
      _endsWith(['holds no server function']),
    );
  });

  test('a migration the app does not ask for, or one that is missing, ends the build', () {
    expect(
      () => _transform({...completeSources, 'supabase/migrations/0003_third.sql': 'select 3;\n'}),
      _endsWith(['0003_third.sql', 'asks for 2', 'Set requiredSchemaVersion']),
    );
    expect(
      () => _transform(_without('supabase/migrations/0002')),
      _endsWith(['0001_first.sql', 'asks for 2', 'fetch the migration that is missing']),
    );
    expect(() => _transform(_without('lib/')), _endsWith(['requiredSchemaVersion', 'Put the line back']));
  });

  test('anything but the small file ends the build', () {
    final whole = encodeInstanceBundle(buildInstanceBundle(madeUpRepository(completeSources)));
    for (final text in [whole, '', '{}', '$instanceBundlePlaceholder ']) {
      expect(
        () => _transform({...completeSources, instanceBundleAsset: text}),
        _endsWith(['small fixed file', 'dart run tool/build_instance.dart']),
      );
    }
  });

  group('as Flutter runs it', () {
    ProcessResult run(List<String> args) =>
        Process.runSync(Platform.resolvedExecutable, ['run', 'bin/deskilo_asset_gzip.dart', ...args]);

    test('a problem is an exit code and a sentence, and no file', () {
      final root = madeUpRepository(_without('supabase/functions'));
      final result = run(['--root=$root', '--input=$root/$instanceBundleAsset', '--output=$root/out.json']);
      expect(result.exitCode, 1);
      expect('${result.stderr}'.trim(), startsWith('supabase/functions is missing'));
      expect(File('$root/out.json').existsSync(), isFalse);
    });

    test('without the two paths it says how it is called', () {
      expect(run(['--input=x']).exitCode, 64);
    });

    test('the repository is the one the package lies in, whatever the working folder', () {
      const repository = '../..';
      final scratch = madeUpRepository({});
      final result = run(['--input=$repository/$instanceBundleAsset', '--output=$scratch/out.json']);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(
        gzip.decode(File('$scratch/out.json').readAsBytesSync()),
        instanceBundleBytes(buildInstanceBundle(repository)),
      );
    });
  });
}
