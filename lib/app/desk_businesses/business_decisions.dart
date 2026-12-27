// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- the decisions waiting for the person in each business of the summary: read per business with the inbox's
// own rule, each on its own, so one that fails never hides the others.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/events/domain/workspace_event.dart' show eventsAwaitingDecisionBy, mayDecideAlone;
import '../../features/events/providers/event_providers.dart' show eventRepositoryProvider;
import '../../features/workspace/providers/workspace_providers.dart' show myMembershipsProvider;

/// How many events of [workspaceId] wait for the person's decision: the inbox's own rule, read for that business.
final businessDecisionsProvider = FutureProvider.autoDispose.family<int, String>((ref, workspaceId) async {
  final repository = ref.watch(eventRepositoryProvider);
  final member = (await ref.watch(myMembershipsProvider.future)).where((m) => m.workspaceId == workspaceId).firstOrNull;
  if (member == null) return 0;
  final events = await repository.fetchEvents(workspaceId);
  final policies = await repository.fetchValidationPolicies(workspaceId);
  final decisions = await repository.fetchDecisions(workspaceId, [for (final e in events) e.id]);
  final alone = mayDecideAlone(member, events)
      ? (await repository.fetchDecisionOverview(workspaceId)).alone
      : const <String>{};
  return eventsAwaitingDecisionBy(member, events, policies: policies, decisions: decisions, alone: alone).length;
}, name: 'businessDecisionsProvider');
