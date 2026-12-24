// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The absences' part of What needs you: the sessions nobody is left to teach. Built here, where the features are
// composed, so that neither the sessions nor the workspace imports the other for it (attention_wiring.dart registers it).
import '../../core/navigation/routes.dart';
import '../../features/sessions/providers/member_absence_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/workspace_providers.dart' show currentWorkspaceId;

/// One entry for every session to come that an absence left without a teacher, due when the first of them starts. It
/// opens their list and is gone with the last one settled. For whoever plans the classes.
final openSessionsAttention = AttentionSource(
  id: 'openSessions',
  feature: WorkspaceFeature.memberAbsences,
  permissions: const {WorkspacePermission.manageServices},
  reads: [absencesProvider, absenceSessionsProvider, sessionsWithoutTeacherProvider],
  lines: (ref) async {
    final id = await currentWorkspaceId(ref);
    if (id == null) return const [];
    final open = await ref.watch(sessionsWithoutTeacherProvider(id).future);
    if (open.isEmpty) return const [];
    return [
      Attention(
        kind: AttentionKind.work,
        subject: 'openSessions',
        action: AttentionAction.staffSessions,
        count: open.length,
        route: Routes.openSessions,
        dueOn: oldestOf([for (final o in open) o.session.startsAt]),
      ),
    ];
  },
);
