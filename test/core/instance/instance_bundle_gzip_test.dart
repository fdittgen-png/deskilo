// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Each build packs the bundle it makes from supabase/ (deskilo_asset_gzip). The app reads the packed form and gets the same
// bundle, at a fraction of the size.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/instance/instance_bundle_asset.dart';
import 'package:deskilo_asset_gzip/deskilo_asset_gzip.dart';
import 'package:deskilo_asset_gzip/instance_bundle_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final plain = Uint8List.fromList(instanceBundleBytes(buildInstanceBundle('.')));

  test('the gzipped and the plain asset give the same bundle', () {
    final fromPlain = decodeInstanceBundleAsset(plain);
    final fromGzip = decodeInstanceBundleAsset(gzipDeterministic(plain));
    expect(fromGzip.schema.length, fromPlain.schema.length);
    expect(fromGzip.schemaVersion, fromPlain.schemaVersion);
    expect(
      jsonEncode([for (final m in fromGzip.schema) m.sql]),
      jsonEncode([for (final m in fromPlain.schema) m.sql]),
    );
  });

  test('the build ships a fraction of the plain size', () {
    final packed = gzipDeterministic(plain);
    expect(
      packed.length * 4,
      lessThan(plain.length),
      reason: '${plain.length} → ${packed.length} bytes',
    );
    expect(
      decodeInstanceBundleAsset(Uint8List.fromList(packed)).schema,
      isNotEmpty,
    );
  });
}
