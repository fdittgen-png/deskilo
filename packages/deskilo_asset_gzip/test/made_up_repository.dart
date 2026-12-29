// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:deskilo_asset_gzip/instance_bundle_transformer.dart';
import 'package:test/test.dart';

/// The fewest files a repository needs so that its bundle may be built.
const completeSources = {
  'supabase/migrations/0001_first.sql': 'select 1;\n',
  'supabase/migrations/0002_second.sql': 'select 2;\n',
  'supabase/functions/pay/index.ts': 'export {};\n',
  schemaCompatibilityFile: 'const int requiredSchemaVersion = 2;\n',
  instanceBundleAsset: instanceBundlePlaceholder,
};

/// Writes [files], path to text, into a folder that goes away after the test, and returns that folder.
String madeUpRepository(Map<String, String> files) {
  final root = Directory.systemTemp.createTempSync('made up repository ');
  addTearDown(() => root.deleteSync(recursive: true));
  for (final MapEntry(key: path, value: text) in files.entries) {
    File('${root.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
  }
  return root.path;
}
