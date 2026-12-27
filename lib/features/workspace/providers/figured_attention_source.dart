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

/// The sources whose figure is due when its first thing no longer stands, as an offer that runs out: a figure read before that
/// time is not worded after it.
const _lapsing = {'placeOffers'};

/// The source [id], open with every one of [features] on and every one of [permissions] held; the first feature is the one the
/// work belongs to.
///
/// [single] makes the figure from the list the source's own page reads; [lines] gives the function that words a figure, and
/// watches what it needs besides (a clock) before anything is awaited.
AttentionSource figuredAttentionSource({
  required String id,
  required Future<WaitingFigure> Function(Ref ref, String workspaceId) single,
  required List<Attention> Function(WaitingFigure figure) Function(Ref ref) lines,
  List<WorkspaceFeature> features = const [],
  Set<WorkspacePermission> permissions = const {},
  List<ProviderOrFamily> reads = const [],
}) => AttentionSource(
  id: id,
  feature: features.firstOrNull,
  permissions: permissions,
  reads: reads,
  lines: (ref) async {
    final worded = lines(ref);
    final figures = ref.watch(waitingFiguresProvider);
    final asks = figures.answers && !ref.watch(sourcesReadByListProvider).contains(id);
    final on = ref.watch(enabledFeaturesSyncProvider);
    if (!features.every(on.contains)) return const [];
    final workspaceId = await currentWorkspaceId(ref);
    if (workspaceId == null || !ref.mounted) return const [];
    final key = (workspaceId: workspaceId, source: id);
    final said = switch (asks) {
      true when _lapsing.contains(id) => await standingWaitingFigure(ref, key),
      true => await ref.watch(waitingFigureProvider(key).future),
      false => null,
    };
    if (said != null) return worded(said);
    if (!ref.mounted) return const [];
    return worded(await single(ref, workspaceId));
  },
);
