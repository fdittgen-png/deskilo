// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2576 — the equipment register.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/asset_commands.dart';
import '../data/supabase_workspace_asset_repository.dart';
import '../domain/workspace_asset.dart';
import 'bank_statement_providers.dart' show shownWithSupplierNames;
import 'credit_providers.dart';
import 'recorded_purchases.dart' show recordingAsset, recordingCandidateLine;

final workspaceAssetRepositoryProvider = Provider<WorkspaceAssetRepository>(
  (ref) => SupabaseWorkspaceAssetRepository(ref.watch(moneyClientProvider)),
);

/// Registering equipment and deciding its treatment.
final assetCommandProvider = Provider<AssetCommands>(
  (ref) => AssetCommands(ref.watch(workspaceAssetRepositoryProvider)),
);

/// The register of one workspace, by number, with invented sellers while the app is filmed.
final workspaceAssetsProvider = FutureProvider.autoDispose
    .family<List<WorkspaceAsset>, String>(
      (ref, workspaceId) => shownWithSupplierNames(
        ref,
        workspaceId,
        ref.watch(workspaceAssetRepositoryProvider).fetchAssets(workspaceId),
        (assets, named) => [for (final a in assets) recordingAsset(a, named)],
      ),
      name: 'workspaceAssetsProvider',
    );

/// The equipment lines nobody has registered yet, with invented sellers while the app is filmed: a line is registered by
/// its purchase and its number.
final assetCandidateLinesProvider = FutureProvider.autoDispose
    .family<List<AssetCandidateLine>, String>(
      (ref, workspaceId) => shownWithSupplierNames(
        ref,
        workspaceId,
        ref.watch(workspaceAssetRepositoryProvider).fetchCandidateLines(workspaceId),
        (lines, named) => [for (final l in lines) recordingCandidateLine(l, named)],
      ),
      name: 'assetCandidateLinesProvider',
    );
