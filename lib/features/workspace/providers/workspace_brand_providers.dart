// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 — the active workspace's own look and words (#1277, #1289): its renamed terms, its colours, its office palette and its emblem.
// Re-exported by workspace_providers.dart, which every reader imports.
import 'dart:typed_data';

import 'package:flutter/material.dart' show Color;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../app/theme.dart';
import '../../../core/data/read_to_end.dart';
import '../../../core/images/emblem_bytes.dart';
import '../application/set_wording_term.dart';
import '../application/set_workspace_emblem.dart';
import '../application/workspace_colours.dart';
import '../domain/workspace_branding.dart';
import '../domain/workspace_feature.dart';
import 'active_workspace_providers.dart';
import 'workspace_core_providers.dart';

part 'workspace_brand_providers.g.dart';

/// #1277 S3 — renaming a word, as a decision rather than a repository
/// call (ADR 0024).
///
/// The wording editor is a ROUTE, so nothing can hand it a command the
/// way `availability_screen` hands one to the holidays sheet. This is
/// the seam instead: the provider owns the wiring, the widget says what
/// the owner asked for, and `WordingTerms` decides which write that is.
@riverpod
WordingTerms wordingTerms(Ref ref) =>
    WordingTerms(ref.watch(workspaceRepositoryProvider));

/// #1289 — the decision to give this space its own colour. The contrast
/// check is the app's one implementation (`DeskiloTheme.refusals`),
/// handed in here so `application/` stays pure Dart.
@riverpod
WorkspaceColours workspaceColours(Ref ref) => WorkspaceColours(
      ref.watch(workspaceRepositoryProvider),
      (argb) => [for (final f in DeskiloTheme.refusals(Color(argb))) f.pair],
    );

/// #1277 — the active workspace's own words for allow-listed product
/// terms, `{locale: {key: text}}`.
///
/// Empty in three cases, all of which render the product's own wording:
/// the feature is off, no workspace is selected, or the space renamed
/// nothing. The FLAG is checked here rather than at the 33 call sites —
/// a gate threaded through every legend label and tab title would be a
/// gate nobody could see.
///
/// The words are asked for only where the function is on, so it is held until that is known.
@riverpod
Future<Map<String, dynamic>> lexicon(Ref ref) => readToEnd(ref, () async {
  // #1218 — the repository is watched BEFORE the gap.
  final repository = ref.watch(workspaceRepositoryProvider);
  final features = await ref.watch(enabledFeaturesProvider.future);
  if (!features.contains(WorkspaceFeature.workspaceVocabulary)) {
    return const {};
  }
  final workspaceId = await currentWorkspaceRowId(ref);
  if (workspaceId == null) return const {};
  return repository.fetchLexicon(workspaceId);
});

/// #1289 — the active workspace's brand seed (opaque ARGB), or null for
/// the product's own palette: null while the flag is off, while nothing
/// is loaded yet, and for a workspace that chose nothing. The theme reads
/// this and nothing else, so a test that injects no workspace sees the
/// product colours — branding is off by default in tests by construction.
@Riverpod(keepAlive: true)
int? workspaceBrandSeed(Ref ref) {
  if (!ref.watch(enabledFeaturesSyncProvider).contains(
        WorkspaceFeature.workspaceBranding,
      )) {
    return null;
  }
  final workspace = ref.watch(currentWorkspaceProvider).value;
  if (workspace == null) return null;
  return WorkspaceBranding.fromJson(workspace.branding).seedArgb;
}

/// #1289 — the workspace's own office fills, empty for the product's
/// palette. Same gate as the seed: off the flag, and off a workspace
/// that chose nothing, the plan paints exactly as it always has.
@Riverpod(keepAlive: true)
List<Color> workspaceOfficePalette(Ref ref) {
  if (!ref.watch(enabledFeaturesSyncProvider).contains(
        WorkspaceFeature.workspaceBranding,
      )) {
    return const [];
  }
  final workspace = ref.watch(currentWorkspaceProvider).value;
  if (workspace == null) return const [];
  return [
    for (final argb
        in WorkspaceBranding.fromJson(workspace.branding).officePalette)
      Color(argb),
  ];
}

/// #1289 — one workspace's emblem, or null when it has none or the flag
/// is off. Kept alive and keyed, so the drawer and the switcher share
/// one download per space rather than one per widget.
@Riverpod(keepAlive: true)
Future<Uint8List?> workspaceEmblemOf(Ref ref, String workspaceId) async {
  // #2313 — the space's OWN flag: Me and the entry show other spaces'.
  final repository = ref.watch(workspaceRepositoryProvider);
  final activeOn = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.workspaceBranding);
  final spaces = await ref.watch(myWorkspacesProvider.future);
  final space = spaces.where((w) => w.id == workspaceId).firstOrNull;
  if (!(space == null ? activeOn : brandingOn(space))) return null;
  return repository.fetchWorkspaceEmblem(workspaceId);
}

/// The active workspace's emblem; null while nothing is loaded.
@Riverpod(keepAlive: true)
Future<Uint8List?> workspaceEmblem(Ref ref) async {
  final mine = ref.watch(myWorkspacesProvider);
  final active = ref.watch(activeWorkspaceIdProvider);
  if (!mine.isLoading && !active.isLoading) {
    final workspaces = mine.requireValue;
    final chosen = active.requireValue;
    final workspace = workspaces.where((w) => w.id == chosen).firstOrNull ?? workspaces.firstOrNull;
    if (workspace == null) return null;
    // Listened to, not read once: a source that changes while the picture is on its way is read again only for a
    // listener, and without one the answer would never come.
    return ref.watch(workspaceEmblemOfProvider(workspace.id).future);
  }
  // Either answer brings this here again, before the null below is anybody's.
  await ref.watch(myWorkspacesProvider.future);
  await ref.watch(activeWorkspaceIdProvider.future);
  return null;
}

/// #1289 — the decision behind choosing an emblem. The re-encode needs
/// the engine, so it is handed in here and `application/` stays pure.
@riverpod
Emblems emblems(Ref ref) =>
    Emblems(ref.watch(workspaceRepositoryProvider), emblemPngOf);
