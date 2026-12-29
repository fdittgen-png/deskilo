// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Writes the file that sets up a new server where a person can read it: every migration of supabase/migrations, in order,
// and every server function of supabase/functions with its sources. The app does not need this: each build makes the file
// itself (packages/deskilo_asset_gzip), from the same code.
//
// Usage:
//   dart run tool/build_instance.dart [root]          # writes build/instance/bundle.json
//
// The repository keeps a small fixed file at assets/instance/bundle.json. When a merge has left something else there, this
// puts the small file back.
import 'dart:io';

import 'package:deskilo_asset_gzip/instance_bundle_source.dart';
import 'package:deskilo_asset_gzip/instance_bundle_transformer.dart';

export 'package:deskilo_asset_gzip/instance_bundle_source.dart';

/// Writes the bundle below build/ and repairs the small file of the repository.
void main(List<String> args) {
  final root = args.isEmpty ? '.' : args.first;
  final out = File('$root/build/instance/bundle.json');
  out.parent.createSync(recursive: true);
  final bundle = buildInstanceBundle(root);
  out.writeAsBytesSync(instanceBundleBytes(bundle));
  final schema = bundle['schema'] as List;
  final functions = bundle['functions'] as List;
  stdout.writeln('wrote ${out.path}: ${schema.length} migrations, '
      '${functions.length} functions, ${out.lengthSync()} bytes');
  if (restorePlaceholder(root)) stdout.writeln('put the small file back: $root/$instanceBundleAsset');
}

/// Puts the small fixed file at its place below [root] when anything else stands there, and says whether it had to.
///
/// The scripts that merge branches settle a conflict on this path by taking one side, run this tool and add the path. The
/// side they took may be from before the build made the bundle; the whole bundle must not come back that way.
bool restorePlaceholder(String root) {
  final asset = File('$root/$instanceBundleAsset');
  // The length first: a bundle left there has fifty million bytes, and none of them has to be read.
  if (asset.existsSync() &&
      asset.lengthSync() < 4096 &&
      isInstanceBundlePlaceholder(String.fromCharCodes(asset.readAsBytesSync()))) {
    return false;
  }
  asset.parent.createSync(recursive: true);
  asset.writeAsStringSync(instanceBundlePlaceholder);
  return true;
}
