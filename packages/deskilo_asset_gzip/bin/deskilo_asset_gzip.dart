// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Flutter runs an asset transformer as
//   dart run deskilo_asset_gzip --input=<file> --output=<file>
// A transformer that ends with an error ends the build of the app and the test run.
import 'dart:io';
import 'dart:isolate';

import 'package:deskilo_asset_gzip/instance_bundle_transformer.dart';

/// Makes the packed bundle at --output from the repository this package lies in, or from the one at --root.
Future<void> main(List<String> args) async {
  String? value(String name) {
    for (final a in args) {
      if (a.startsWith('--$name=')) return a.substring(name.length + 3);
    }
    return null;
  }

  final input = value('input');
  final output = value('output');
  if (input == null || output == null) {
    stderr.writeln('usage: deskilo_asset_gzip --input=<file> --output=<file> [--root=<repository>]');
    exitCode = 64;
    return;
  }
  try {
    transformInstanceBundle(root: value('root') ?? await _repository(), input: input, output: output);
  } on InstanceBundleProblem catch (problem) {
    stderr.writeln(problem.message);
    exitCode = 1;
  }
}

/// The repository this package lies in. The working folder is no guide: the catalogue of controls builds the app's assets
/// from a folder of its own.
Future<String> _repository() async {
  final library = await Isolate.resolvePackageUri(Uri.parse('package:deskilo_asset_gzip/deskilo_asset_gzip.dart'));
  return File.fromUri(library!).parent.parent.parent.parent.path;
}
