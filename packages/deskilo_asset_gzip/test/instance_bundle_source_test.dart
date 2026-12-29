// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The file that sets up a server is the same on every system: line ends, path separators and the order in which a file
// system lists its files leave no trace in it.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo_asset_gzip/instance_bundle_source.dart';
import 'package:test/test.dart';

import 'made_up_repository.dart';

/// A source as a checkout with LF and "/" gives it.
InstanceSource _plain(String path, String text) => InstanceSource(path, utf8.encode(text));

/// The same source as a checkout on Windows may give it: CRLF in the text, "\" in the path.
InstanceSource _windows(String path, String text) =>
    InstanceSource(path.replaceAll('/', r'\'), utf8.encode(text.replaceAll('\n', '\r\n')));

const _files = {
  'supabase/migrations/0001_first.sql': 'select 1;\n-- é\n',
  'supabase/migrations/0002_second.sql': 'select 2;\n',
  'supabase/functions/_shared/money.ts': 'export {};\n',
  'supabase/functions/pay-now/index.ts': "import '../_shared/money.ts';\n",
  'supabase/functions/pay/a-b.ts': 'export {};\n',
  'supabase/functions/pay/a/b.ts': 'export {};\n',
  'supabase/functions/pay/Z.ts': 'export {};\n',
  'supabase/functions/pay/index.ts': "import './a/b.ts';\n",
};

void main() {
  final wanted = instanceBundleBytes(instanceBundleOf([for (final f in _files.entries) _plain(f.key, f.value)]));

  test('a checkout on Windows gives the same bytes', () {
    final windows = [for (final f in _files.entries) _windows(f.key, f.value)];
    expect(windows.first.path, 'supabase/migrations/0001_first.sql');
    expect(instanceBundleBytes(instanceBundleOf(windows)), wanted);
    expect(utf8.decode(wanted), isNot(contains(r'\r')));
  });

  test('the order in which the files are listed changes nothing', () {
    final listed = [for (final f in _files.entries.toList().reversed) _plain(f.key, f.value)];
    expect(instanceBundleBytes(instanceBundleOf(listed)), wanted);
  });

  test('the order goes by code unit, functions by their name alone', () {
    final functions = (jsonDecode(utf8.decode(wanted)) as Map)['functions'] as List;
    expect([for (final f in functions) (f as Map)['slug']], ['pay', 'pay-now']);
    expect(
      [for (final f in (functions.first as Map)['files'] as List) (f as Map)['name']],
      ['pay/Z.ts', 'pay/a-b.ts', 'pay/a/b.ts', 'pay/index.ts', '_shared/money.ts'],
    );
  });

  test('the bytes are the indented JSON and a line end', () {
    final bundle = instanceBundleOf([_plain('supabase/migrations/0001_first.sql', '-- é "x"\n')]);
    expect(utf8.decode(instanceBundleBytes(bundle)), '${encodeInstanceBundle(bundle)}\n');
    expect(
      encodeInstanceBundle(bundle),
      '{\n "schema": [\n  {\n   "name": "0001_first.sql",\n   "sql": "-- é \\"x\\"\\n"\n  }\n ],\n "functions": []\n}',
    );
  });

  test('a folder is read whole; tests, loose files and what a system leaves behind stay out', () {
    final repository = madeUpRepository({
      ..._files,
      'supabase/migrations/notes.md': 'x',
      'supabase/functions/exposure.json': '{}',
      'supabase/functions/pay/a/b_test.ts': 'x',
      'supabase/functions/pay/.DS_Store': 'x',
      'supabase/functions/.cache/x/index.ts': 'x',
    });
    final list = InstanceSourceList.of(repository);
    expect(list.files, unorderedEquals(_files.keys));
    expect(list.folders, [
      'supabase/functions',
      'supabase/functions/_shared',
      'supabase/functions/pay',
      'supabase/functions/pay-now',
      'supabase/functions/pay/a',
      'supabase/migrations',
    ]);
    expect(instanceBundleBytes(buildInstanceBundle(repository)), wanted);
    expect(instanceBundleBytes(buildInstanceBundle('$repository/')), wanted);
  });

  test('a folder that is missing gives an empty list, for the check to refuse', () {
    final list = InstanceSourceList.of(Directory.systemTemp.path + Platform.pathSeparator + 'no such repository');
    expect(list.files, isEmpty);
    expect(list.folders, isEmpty);
  });
}
