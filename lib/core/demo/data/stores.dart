// SPDX-License-Identifier: AGPL-3.0-or-later
//
// ADR 0028 (#1373) — the in-memory stores the Demo environment runs on:
// preferences, the active workspace, the cache, the badge, the files.
// Moved out of test/helpers/mock_providers.dart so Demo can mount them;
// the suite reaches them through the same import as before.

import 'dart:async';
import 'dart:typed_data' show Uint8List;

import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/badge/app_badge.dart';
import 'package:deskilo/core/cache/cache_store.dart';
import 'package:deskilo/core/demo/data/demo_configuration_fence.dart';
import 'package:deskilo/core/scan/front_camera.dart';
import 'package:deskilo/core/storage/active_workspace_store.dart';
import 'package:deskilo/features/workspace/domain/configuration_refusal.dart';
import 'package:deskilo/features/workspace/domain/workspace_export_bundle.dart';
import 'package:deskilo/features/workspace/domain/workspace_import.dart';
import 'package:deskilo/features/workspace/domain/workspace_xml.dart';

/// In-memory [CacheStore] so widget tests never touch the filesystem.
class InMemoryCacheStore implements CacheStore {
  final Map<String, CacheEntry> entries = {};

  @override
  Future<CacheEntry?> get(String key) async => entries[key];

  @override
  Future<void> put(String key, Object? payload,
      {required Duration ttl}) async {
    entries[key] =
        // Real clock on purpose: freshness is measured against the wall
        // clock inside CacheStore, so a pinned storedAt would make every
        // entry read as expired.
        CacheEntry(payload: payload, storedAt: DateTime.now(), ttl: ttl);
  }

  @override
  Future<void> invalidatePrefix(String prefix) async {
    entries.removeWhere((key, _) => key.startsWith(prefix));
  }

  @override
  Future<int> evictExpired() async {
    final before = entries.length;
    entries.removeWhere((_, e) => e.age > e.ttl * 3);
    return before - entries.length;
  }
}

/// In-memory [FrontCameraStore] so widget tests never touch
/// SharedPreferences; front camera by default, like production.
/// #780 — the device's chosen Supabase endpoint; null = the app's own.
class InMemoryBackendSettingsStore implements BackendSettingsStore {
  BackendEndpoint? value;

  /// #1651 — the pending switch, until the (simulated) restart.
  BackendSwitchRecord? pending;

  @override
  Future<BackendEndpoint?> read() async => value;

  @override
  Future<void> write(BackendEndpoint? endpoint) async => value = endpoint;

  @override
  Future<BackendSwitchRecord?> readSwitch() async => pending;

  @override
  Future<void> writeSwitch(BackendSwitchRecord? record) async =>
      pending = record;
}

class InMemoryFrontCameraStore implements FrontCameraStore {
  /// Null = never chosen (#773): the surface's own default applies.
  bool? value;

  @override
  Future<bool?> read() async => value;

  @override
  Future<void> write({required bool enabled}) async => value = enabled;
}

/// The account [InMemoryActiveWorkspaceStore.value] and
/// [InMemoryDefaultWorkspaceStore.value] read and write: the suite's
/// signed-in person (`FakeAuthRepository.signedIn`).
const String _kInMemoryStoreAccount = 'user-1';

/// In-memory [ActiveWorkspaceStore] so widget tests never touch
/// SharedPreferences platform channels. Per account since #1823.
class InMemoryActiveWorkspaceStore implements ActiveWorkspaceStore {
  final Map<String, String> byAccount = {};

  /// The entry of [_kInMemoryStoreAccount].
  String? get value => byAccount[_kInMemoryStoreAccount];
  set value(String? id) => id == null
      ? byAccount.remove(_kInMemoryStoreAccount)
      : byAccount[_kInMemoryStoreAccount] = id;

  @override
  Future<String?> read(String account) async => byAccount[account];

  @override
  Future<void> write(String account, String? workspaceId) async =>
      workspaceId == null
          ? byAccount.remove(account)
          : byAccount[account] = workspaceId;
}

/// In-memory [DefaultWorkspaceStore] (#322) so widget tests never touch
/// SharedPreferences. Per account since #1823.
class InMemoryDefaultWorkspaceStore implements DefaultWorkspaceStore {
  final Map<String, String> byAccount = {};

  /// The entry of [_kInMemoryStoreAccount].
  String? get value => byAccount[_kInMemoryStoreAccount];
  set value(String? id) => id == null
      ? byAccount.remove(_kInMemoryStoreAccount)
      : byAccount[_kInMemoryStoreAccount] = id;

  @override
  Future<String?> read(String account) async => byAccount[account];

  @override
  Future<void> write(String account, String? workspaceId) async =>
      workspaceId == null
          ? byAccount.remove(account)
          : byAccount[account] = workspaceId;
}

/// App-icon badge fake (#426): records every count written.
class FakeAppBadge implements AppBadge {
  final counts = <int>[];

  @override
  Future<void> update(int count) async => counts.add(count);
}

/// #1310 — a workspace's stored files, keyed by path under its prefix.
class FakeWorkspaceFiles implements WorkspaceFilesRepository {
  FakeWorkspaceFiles([Map<String, List<int>>? files]) : files = files ?? {};
  final Map<String, List<int>> files;
  @override
  Future<List<String>> listFiles(String workspaceId) async =>
      files.keys.toList()..sort();
  @override
  Future<Uint8List> download(String workspaceId, String path) async =>
      Uint8List.fromList(files[path]!);

  /// #1636 — every export recorded as recovery evidence, in order.
  final List<({String workspaceId, String sha256, int rowCount})>
      recordedExports = [];

  @override
  Future<void> recordExport(
    String workspaceId, {
    required String sha256,
    required int rowCount,
  }) async =>
      recordedExports.add(
          (workspaceId: workspaceId, sha256: sha256, rowCount: rowCount));

  /// #2860 — the tables the demo answers for `export_workspace_records`.
  List<ExportedTable> records = const [];

  @override
  Future<List<ExportedTable>> fetchRecords(String workspaceId) async =>
      records;
}

/// #1373 — the configuration import and export, in memory.
///
/// Demo has no server to import into, so this keeps the tree the session
/// exported and hands it back: enough for the journey that shows what an
/// export looks like, and nothing that could reach a project.
class InMemoryWorkspaceImport implements WorkspaceImportRepository {
  InMemoryWorkspaceImport({this.placeOf});

  /// #4028 — the currency and country of a Demo business: its export
  /// states them, and an import into another one is fenced as the
  /// server fences it (0779).
  final ({String currency, String country})? Function(String workspaceId)? placeOf;

  final Map<String, Map<String, Object?>> configurations = {};
  final List<String> importedPlans = [];

  @override
  Future<void> importFloorPlan(String workspaceId, WorkspaceXmlData data) async {
    importedPlans.add(workspaceId);
  }

  @override
  Future<Map<String, Object?>> exportConfiguration(String workspaceId) async {
    final tree = configurations[workspaceId] ?? const <String, Object?>{};
    final place = placeOf?.call(workspaceId);
    if (place == null) return tree;
    return {
      ...tree,
      'workspace': {
        ...?(tree['workspace'] as Map?)?.cast<String, Object?>(),
        'currency_code': place.currency,
        'country_code': place.country,
      },
    };
  }

  @override
  Future<List<ConfigurationRefusal>> importConfiguration(
      String workspaceId, Map<String, Object?> configuration) async {
    final taken = _taken(workspaceId, configuration);
    // A part that arrives alone changes that part only, as on the server.
    final standing = configurations[workspaceId];
    final (own, arrived) = (standing?['tables'], taken.configuration['tables']);
    configurations[workspaceId] = {
      ...?standing,
      ...taken.configuration,
      if (own is Map || arrived is Map)
        'tables': {if (own is Map) ...own.cast<String, Object?>(), if (arrived is Map) ...arrived.cast<String, Object?>()},
    }..remove('plan_follows');
    return taken.refused;
  }

  @override
  Future<List<ConfigurationRefusal>> previewConfiguration(
          String workspaceId, Map<String, Object?> configuration) async =>
      _taken(workspaceId, configuration).refused;

  /// What the business [workspaceId] takes of [configuration], and what stays out: the preview and the import say the
  /// same because both ask here.
  ({Map<String, Object?> configuration, List<ConfigurationRefusal> refused}) _taken(
      String workspaceId, Map<String, Object?> configuration) {
    final clashes = withoutDemoClashes(configuration, configurations[workspaceId] ?? const {});
    final place = placeOf?.call(workspaceId);
    if (place == null) return clashes;
    final fenced = fenceDemoConfiguration(clashes.configuration, currency: place.currency, country: place.country);
    return (configuration: fenced.configuration, refused: [...clashes.refused, ...fenced.refused]);
  }
}
