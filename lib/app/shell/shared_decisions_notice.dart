// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Somebody who approved the bills alone is no longer alone: said once, when a second person gets the right while the app
// is open. Nothing is asked, and nobody is told who was not deciding alone before.
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/privacy/recording_providers.dart';
import '../../core/ui/app_snack.dart';
import '../../features/events/providers/event_providers.dart';
import '../../features/money/domain/own_decision.dart';
import '../../features/money/presentation/own_decision_words.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../features/workspace/providers/workspace_roles_providers.dart';
import '../../l10n/app_localizations.dart';

/// Who else approves the bills of the active business, for a reader who approves them; null for everybody else, and
/// where the business keeps no purchases. Read again when the members or their roles change.
@visibleForTesting
final billPartnersProvider = FutureProvider.autoDispose<({String workspaceId, DecisionWaits others})?>((ref) async {
  final repository = ref.watch(eventRepositoryProvider);
  final approves =
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.approveExpenses) &&
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.purchases);
  if (!approves) return null;
  final pending = ref.watch(currentWorkspaceProvider.future);
  // waited for, so one change of the people is one question to the server
  final people = ref.watch(workspaceMembersProvider.future);
  final roles = ref.watch(workspaceRoleAssignmentsProvider.future);
  final workspace = await pending;
  await people;
  await roles;
  if (workspace == null) return null;
  final others = (await repository.fetchDecisionOverview(workspace.id)).bills;
  return others == null ? null : (workspaceId: workspace.id, others: others);
}, retry: (_, _) => null);

/// Watched from the shell's build: the first person who approves bills beside the reader is named once.
void watchSharedDecisions(WidgetRef ref, AppLocalizations l10n) {
  ref.listen(billPartnersProvider, (previous, next) {
    final before = previous?.value;
    final now = next.value;
    if (next.isLoading || before == null || now == null || !ref.context.mounted) return;
    // another business is another list of people, not somebody new
    if (before.workspaceId != now.workspaceId) return;
    bool nobody(DecisionWaits w) => w.who.isEmpty && w.more <= 0;
    if (!nobody(before.others) || nobody(now.others)) return;
    final who = decisionPeople(l10n, now.others, filming: ref.read(recordingPrivacyProvider));
    AppSnack.info(ref.context, l10n.decideTogetherNow(who));
  });
}
