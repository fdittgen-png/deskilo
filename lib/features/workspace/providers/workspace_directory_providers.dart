// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 — what the active workspace lists beside its members: its documents, sites and templates, my development spaces, and whether mentions name the person.
// Re-exported by workspace_providers.dart, which every reader imports.

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/site.dart';
import '../domain/workspace.dart';
import '../domain/workspace_document.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_template.dart';
import 'workspace_core_providers.dart';

part 'workspace_directory_providers.g.dart';

/// ISO weekdays (1=Mon..7=Sun) the active workspace is open on (#127).
/// The document library (#500) — RLS trims rows to the caller's role.
@riverpod
Future<List<WorkspaceDocument>> workspaceDocuments(Ref ref) async {
  final repository = ref.watch(workspaceRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  return repository.fetchDocuments(workspaceId);
}

/// #945 — the workspace's sites, default first.
@riverpod
Future<List<Site>> sites(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap.
  final repository = ref.watch(workspaceRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  return repository.fetchSites(workspaceId);
}

/// #974 — the sites of one workspace the person belongs to, for the
/// profiles list (which spans every workspace, not only the active one).
@riverpod
Future<List<Site>> sitesOf(Ref ref, String workspaceId) =>
    ref.watch(workspaceRepositoryProvider).fetchSites(workspaceId);

/// #1120 — every template the member may read. Invalidated by the
/// library screen after a save, a share or a delete.
@riverpod
Future<List<WorkspaceTemplate>> workspaceTemplates(Ref ref) =>
    ref.watch(workspaceRepositoryProvider).fetchWorkspaceTemplates();

/// My development spaces: test data that Me shows apart and never counts.
@riverpod
Set<String> myDevelopmentWorkspaceIds(Ref ref) => {for (final w in ref.watch(myWorkspacesProvider).value ?? const <Workspace>[]) if (w.isDevelopment) w.id};

/// #2216 — whether a mention picked in a message names the person for the
/// server (`[at:id|name]`, notified) or stays the plain `@name`.
@riverpod
bool messageMentionsOn(Ref ref) => ref
    .watch(enabledFeaturesSyncProvider)
    .contains(WorkspaceFeature.messageMentions);
