// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A source of What needs you whose lines are made of a figure. The figure comes from the server's one read of the business or,
// where the server gives none, from the source's own list: the lines are the same code either way.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../domain/attention.dart';
import '../domain/waiting_figures.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_permission.dart';
import 'attention_sources.dart';
import 'waiting_figures.dart';
import 'workspace_providers.dart';

/// The source [id], open with [feature], [alsoNeeds] and [permissions].
///
/// [single] makes the figure from the list the source's own page reads; [lines] gives the function that words a figure, and
/// watches what it needs besides (a clock) before anything is awaited. [fromList] says when the list is read although the
/// server gives figures.
AttentionSource figuredAttentionSource({
  required String id,
  required Future<WaitingFigure> Function(Ref ref, String workspaceId) single,
  required List<Attention> Function(WaitingFigure figure) Function(Ref ref) lines,
  WorkspaceFeature? feature,
  Set<WorkspaceFeature> alsoNeeds = const {},
  Set<WorkspacePermission> permissions = const {},
  List<ProviderOrFamily> reads = const [],
  bool Function(Ref ref)? fromList,
}) => AttentionSource(
  id: id,
  feature: feature,
  permissions: permissions,
  reads: reads,
  lines: (ref) async {
    final worded = lines(ref);
    final figures = ref.watch(waitingFiguresProvider);
    final asks = figures.answers && !(fromList?.call(ref) ?? false);
    final features = ref.watch(enabledFeaturesSyncProvider);
    if (!alsoNeeds.every(features.contains)) return const [];
    final workspaceId = await currentWorkspaceId(ref);
    if (workspaceId == null || !ref.mounted) return const [];
    final said = asks ? await ref.watch(waitingFigureProvider((workspaceId: workspaceId, source: id)).future) : null;
    if (said != null) return worded(said);
    if (!ref.mounted) return const [];
    return worded(await single(ref, workspaceId));
  },
);
