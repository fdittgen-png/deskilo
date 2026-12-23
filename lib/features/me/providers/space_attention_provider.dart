// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2313 — the app icon says "1", but not WHERE. Each of my spaces on
// Me › Home carries its own count, so the person sees which space and
// which side (production or development) the notifications belong to.
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../directory/domain/messenger.dart';
import '../../directory/providers/messenger_providers.dart';
import '../../events/providers/attention_providers.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/my_waiting.dart';
import 'my_waiting_provider.dart';

part 'space_attention_provider.g.dart';

/// What waits for me in each space, by workspace id.
///
/// The space I am in counts exactly what its inbox counts (#5193), which is
/// also the app icon's number. Every
/// other space counts its unread conversations, muted and archived ones
/// staying quiet as they do on the Messages badge, and what waits there for my
/// decision ([waiting]). Something that could not be read adds nothing.
@visibleForTesting
Map<String, int> spaceAttention({
  required UnifiedInbox? inbox,
  List<BusinessWaiting> waiting = const [],
  String? activeId,
  int activeCount = 0,
}) {
  final counts = <String, int>{};
  for (final entry in inbox?.entries ?? const <InboxEntry>[]) {
    final id = entry.workspaceId;
    if (id == null || id == activeId) continue;
    final flags = entry.flags;
    if ((flags?.muted ?? false) || (flags?.archived ?? false)) continue;
    if (entry.unread <= 0) continue;
    counts[id] = (counts[id] ?? 0) + entry.unread;
  }
  for (final w in waiting) {
    if (w.workspaceId == activeId || w.count <= 0) continue;
    counts[w.workspaceId] = (counts[w.workspaceId] ?? 0) + w.count;
  }
  if (activeId != null && activeCount > 0) counts[activeId] = activeCount;
  return counts;
}

@riverpod
Map<String, int> spaceAttentionCounts(Ref ref) {
  final inbox = ref.watch(messengerInboxProvider);
  final active = ref.watch(currentWorkspaceProvider).value;
  return spaceAttention(
    inbox: inbox.isReloading ? null : inbox.value,
    waiting: ref.watch(myWaitingProvider).value ?? const [], // empty-ok: Needs you says a failed read
    activeId: active?.id,
    activeCount: ref.watch(workspaceAttentionProvider).total,
  );
}
