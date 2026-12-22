// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Writes the surface manifest (test/fixtures/surface_manifest.json): every place a page opens a surface, mapped to
// the route or surface that reaches it, its access, features, seed, locale and test key. test/lint/
// surface_manifest_test.dart fails when a launch site has no row or a row has no launch site.
//
//   dart run tool/build_surface_manifest.dart          write the manifest
//   dart run tool/build_surface_manifest.dart --check  only say what is missing or stale
import 'dart:io';

import 'surface_manifest/manifest.dart';

void main(List<String> args) {
  final root = Directory.current.path;
  final built = buildManifest(root);
  if (args.contains('--check')) {
    final problems = manifestProblems(
      built.rows.map((r) => r.key),
      readManifestKeys(root) ?? {},
    )..forEach(stdout.writeln);
    exitCode = problems.isEmpty ? 0 : 1;
    return;
  }
  File('$root/$manifestPath')
      .writeAsStringSync(encodeManifest(built.rows, built.routes));
  final excluded = built.rows.where((r) => r.excluded != null).length;
  final unresolved = built.rows.where((r) => r.unresolved != null).length;
  stdout.writeln(
    'manifest written: ${built.rows.length} launch site(s), ${built.rows.length - excluded - unresolved} resolved, '
    '$unresolved unresolved, $excluded excluded',
  );
}
