// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What needs you of the server itself: the question about the old records of
// a business that moved, and my own assistant access, when it
// ends within the days the connect checklist warns of. It reads what that
// checklist reads and asks the checklist itself whether the end is close, so
// the line and the checklist's warning never disagree. Built here, where the
// features are composed, so neither the assistant nor the workspace imports
// the other for it (attention_wiring.dart registers it).
import '../../core/time/clock.dart';
import '../../features/auth/providers/auth_providers.dart';
import '../../features/mcp/application/connect_checklist.dart';
import '../../features/mcp/presentation/connect_assistant_screen.dart'
    show connectAssistantRoute;
import '../../features/mcp/providers/business_moved_providers.dart';
import '../../features/mcp/providers/mcp_providers.dart';
import '../../features/mcp/providers/old_records_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/business_old_records.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The installation's sources, in the order lib/app registers them.
final installationAttentionSources = [_assistantAccessAttention, _oldRecordsAttention];

/// The old records of a business that moved, from the day its owner is asked until the answer. A business that works here costs one
/// read, whether it has moved, and nobody but its owner costs more.
final _oldRecordsAttention = AttentionSource(
  id: 'oldRecords',
  feature: WorkspaceFeature.businessesOnOtherServers,
  permissions: {WorkspacePermission.workspaceSettings},
  reads: [currentWorkspaceProvider, myMemberProvider, businessMovedProvider, oldRecordsProvider],
  lines: (ref) async {
    final workspace = await ref.watch(currentWorkspaceProvider.future);
    final me = await ref.watch(myMemberProvider.future);
    if (workspace == null || !(me?.isOwner ?? false)) return const [];
    if ((await ref.watch(businessMovedProvider(workspace.id).future)).value == null) return const [];
    final read = (await ref.watch(oldRecordsProvider(workspace.id).future)).value;
    if (read == null || read.state != OldRecordsState.asks) return const [];
    return [
      Attention(
        kind: AttentionKind.instance,
        subject: 'oldRecords',
        action: AttentionAction.answerOldRecords,
        waitingSince: read.asksAt,
        business: read.name,
      ),
    ];
  },
);

/// My assistant access, approved and ending soon: one line, due on the day
/// it ends, opening the connect checklist where it is asked for again. Every
/// member may connect an assistant where the business offers them, so no
/// permission is asked; the business's switch is. The access is the
/// person's own, so the line stands among their own work ("Yours"), where a
/// plain member who connected an assistant meets it too.
final _assistantAccessAttention = AttentionSource(
  id: 'assistantAccess',
  feature: WorkspaceFeature.mcpAccess,
  reads: [
    currentMcpContextProvider,
    mcpAccessStatusProvider,
    myDatabaseCapabilitiesProvider,
  ],
  lines: (ref) async {
    // The clock is watched before the first await, as every watch should be.
    final now = ref.watch(realClockProvider).now();
    final scope = await ref.watch(currentMcpContextProvider.future);
    if (scope == null) return const [];
    final (status, capabilities) = await (
      ref.watch(mcpAccessStatusProvider(scope).future),
      ref.watch(myDatabaseCapabilitiesProvider.future),
    ).wait;
    final checklist = ConnectChecklist.derive(
      status: status,
      capabilities: capabilities,
      now: now,
    );
    if (!checklist.accessExpiresSoon) return const [];
    return [
      Attention(
        kind: AttentionKind.yours,
        subject: 'assistantAccess',
        action: AttentionAction.renewAssistantAccess,
        route: connectAssistantRoute,
        dueOn: capabilities.eligibleUntil,
      ),
    ];
  },
);
