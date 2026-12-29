// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The tool writes the file that sets up a server below build/. In the repository it writes one thing only: the small fixed
// file, when a merge has left something else in its place.
import 'dart:io';

import 'package:deskilo_asset_gzip/instance_bundle_transformer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/build_instance.dart' as tool;

void main() {
  late Directory root;
  File at(String path) => File('${root.path}/$path');
  void put(String path, String text) => at(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() {
    root = Directory.systemTemp.createTempSync('build_instance');
    put('supabase/migrations/0001_x.sql', 'select 1;');
    put('supabase/functions/pay/index.ts', 'export {};');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('the bundle goes to build/, the small file stays as it is', () {
    put(instanceBundleAsset, instanceBundlePlaceholder);
    final before = at(instanceBundleAsset).lastModifiedSync();
    tool.main([root.path]);
    expect(at('build/instance/bundle.json').readAsBytesSync(),
        tool.instanceBundleBytes(tool.buildInstanceBundle(root.path)));
    expect(at(instanceBundleAsset).readAsStringSync(), instanceBundlePlaceholder);
    expect(at(instanceBundleAsset).lastModifiedSync(), before);
    expect(tool.restorePlaceholder(root.path), isFalse);
  });

  test('a whole bundle that a merge brought back gives way to the small file', () {
    tool.main([root.path]);
    for (final left in [at('build/instance/bundle.json').readAsStringSync(), 'x' * 5000, '']) {
      put(instanceBundleAsset, left);
      tool.main([root.path]);
      expect(at(instanceBundleAsset).readAsStringSync(), instanceBundlePlaceholder);
    }
  });

  test('a small file that is missing is written', () {
    tool.main([root.path]);
    expect(at(instanceBundleAsset).readAsStringSync(), instanceBundlePlaceholder);
  });
}
