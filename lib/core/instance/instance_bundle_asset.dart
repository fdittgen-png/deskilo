// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:archive/archive.dart' show GZipDecoder;
import 'package:flutter/foundation.dart' show Uint8List, kIsWeb, visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../backend/auth_callback_guard.dart';
import '../trace/traced_compute.dart';
import 'deployment_base_native.dart'
    if (dart.library.js_interop) 'deployment_base_web.dart';
import 'instance_builder.dart';
import 'instance_bundle.dart';
import 'instance_doctor.dart';
import 'instance_policies.dart';
import 'management_api.dart';
import 'schema_compatibility.dart';

part 'instance_bundle_asset.g.dart';

/// The bundled schema and functions, read from the app's assets, where the
/// build put them packed. Decoded and parsed off the UI isolate.
///
/// Every set-up and every check of a server reads the bundle here, so this is
/// where one of another version is refused.
Future<InstanceBundle> _loadInstanceBundleAsset() async {
  final data = await rootBundle.load(InstanceBundle.assetPath);
  final bundle = await tracedCompute(
    decodeInstanceBundleAsset,
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    area: 'instance',
    what: 'the instance bundle decoding',
  );
  if (int.tryParse(bundle.schemaVersion) != requiredSchemaVersion) {
    throw InstanceBundleUnusable(
      'the bundle ends at migration ${bundle.schemaVersion}, the app needs $requiredSchemaVersion',
    );
  }
  return bundle;
}

/// The bundle from the asset's bytes, packed as a build writes them or plain.
@visibleForTesting
InstanceBundle decodeInstanceBundleAsset(Uint8List bytes) {
  final gzipped = bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b;
  return parseInstanceBundle(
    utf8.decode(gzipped ? const GZipDecoder().decodeBytes(bytes) : bytes),
  );
}

/// Configure the deployment base while keeping guard redirects within it.
Map<String, Object?> instanceAuthPatchForRuntime() {
  if (!kIsWeb) return InstanceAuthConfig.patch;
  final base = deploymentBaseUri()!;
  final patch = InstanceAuthConfig.patchForWebBase(base);
  final callback = bootAuthCallbackGuard?.callback;
  if (callback != null) {
    final site = Uri.parse(patch['site_url']! as String);
    final prefix = site.path.endsWith('/') ? site.path : '${site.path}/';
    final webCallback = callback.scheme == 'http' || callback.scheme == 'https';
    if (!webCallback || callback.host.isEmpty || callback.userInfo.isNotEmpty ||
        callback.origin != site.origin ||
        (callback.path != site.path && !callback.path.startsWith(prefix))) {
      throw StateError('The sign-in callback is outside the deployment base; check the web build and reload.');
    }
  }
  return patch;
}

/// How the wizard gets its bundle — the asset, or a small one in tests.
@Riverpod(keepAlive: true)
Future<InstanceBundle> Function() instanceBundleLoader(Ref ref) =>
    _loadInstanceBundleAsset;

/// How the wizard talks to Supabase for a given access token — the real
/// API, or a fake in tests. The token lives in the wizard's state only.
@Riverpod(keepAlive: true)
SupabaseManagement Function(String accessToken) supabaseManagementFactory(
        Ref ref) =>
    DioSupabaseManagement.new;

/// #1308 S3 — the in-app doctor: the same `InstanceDoctor.examine` the CLI
/// runs, judged against the bundle and the lists of policies and rights this app carries.
/// One runner for the wizard's finish and the Server screen's full check
/// (#1309); tests replace it with canned findings.
@Riverpod(keepAlive: true)
Future<List<DoctorFinding>> Function(SupabaseManagement api, String projectRef)
    instanceDoctorRunner(Ref ref) => (api, projectRef) async {
          final bundle = await ref.read(instanceBundleLoaderProvider)();
          final policies = await loadInstancePoliciesAsset();
          final grants = await loadInstanceGrantsAsset();
          return InstanceDoctor(api, expectedAuth: instanceAuthPatchForRuntime()).examine(
            projectRef,
            required: int.tryParse(bundle.schemaVersion) ?? requiredSchemaVersion,
            bundleMigrations: [for (final m in bundle.schema) m.name],
            expectedPolicies: policies,
            expectedGrants: grants,
          );
        };
