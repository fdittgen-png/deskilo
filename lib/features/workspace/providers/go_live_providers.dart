// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the open business goes live and who may take it there, read once for the check page and the switch in the settings.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/go_live_way.dart';
import '../domain/role_assignment.dart';
import '../domain/workspace.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_permission.dart';
import 'sample_data_providers.dart';
import 'workspace_clock_providers.dart';
import 'workspace_providers.dart';
import 'workspace_roles_providers.dart';

/// Whether the person may say if the open business is real or a test: its owner or an active co-owner, and only with the
/// right to configure it, which the server asks for as well.
final mayDeclareEnvironmentProvider = Provider<bool>(
  (ref) =>
      (ref.watch(myMemberProvider).value?.actsAsOwner ?? false) &&
      ref
          .watch(myPermissionsProvider)
          .contains(WorkspacePermission.manageConfiguration),
  name: 'mayDeclareEnvironmentProvider',
);

/// The way the open test business goes live for the person; null while something it hangs on is still being read. What
/// could not be read keeps nobody out: the server decides again, and says why it refuses.
final goLiveWayProvider = Provider.autoDispose<GoLiveWay?>((ref) {
  final business = ref.watch(currentWorkspaceProvider).value;
  final mine = ref.watch(myWorkspacesProvider).value;
  final me = ref.watch(myMemberProvider).value;
  if (business == null || mine == null || me == null) return null;
  final other = otherSideOf(business, mine);
  RealSideRights there = (deploymentsOn: null, guideOn: null, held: null);
  var staysTest = false, sampleData = false;
  if (other != null && !other.isDevelopment) {
    final functions = ref.watch(enabledFeaturesOfProvider(other.id));
    final held = ref.watch(_myRightsInProvider(other.id));
    if (_unread(functions) || _unread(held)) return null;
    there = (
      deploymentsOn: functions.value?.contains(WorkspaceFeature.deployments),
      guideOn: functions.value?.contains(WorkspaceFeature.setupGuide),
      held: held.value,
    );
  } else {
    final date = ref.watch(workspaceClockProvider(business.id));
    if (_unread(date)) return null;
    staysTest = date.value?.clock.staysTest ?? false;
    // Only who can declare it real is told what to clear first.
    if (me.actsAsOwner && !staysTest) {
      final batch = ref.watch(sampleDataStatusProvider(business.id));
      if (_unread(batch)) return null;
      // A read that failed after another one still holds what that one found, which may be cleared since.
      sampleData = !batch.hasError && batch.value != null;
    }
  }
  return goLiveWayOf(
    business: business,
    other: other,
    there: there,
    actsAsOwner: me.actsAsOwner,
    staysTest: staysTest,
    sampleData: sampleData,
  );
}, name: 'goLiveWayProvider');

/// Whether [read] has neither an answer nor a failure yet.
bool _unread(AsyncValue<Object?> read) => !read.hasValue && !read.hasError;

/// What the person may do in one of their businesses that is not open, the roles that business made itself included.
final _myRightsInProvider = FutureProvider.autoDispose
    .family<Set<WorkspacePermission>, String>((ref, id) async {
      final repository = ref.watch(workspaceRolesRepositoryProvider);
      final member = ref.watch(myMemberOfProvider(id).future)..ignore();
      final business = (await ref.watch(myWorkspacesProvider.future))
          .where((w) => w.id == id)
          .firstOrNull;
      final me = await member;
      if (business == null || me == null) return const {};
      final functions = effectiveFeatures(
        resolveEnabledFeatures(business.featureFlags),
      );
      if (!functions.contains(WorkspaceFeature.customRoles)) {
        return effectivePermissions(me, business);
      }
      final roles = await repository.fetchRoles(id);
      final held = rolesHeldBy(
        me.id,
        roles,
        await repository.fetchAssignments(id),
      );
      return effectivePermissions(
        me,
        business,
        custom: {
          for (final role in held)
            if (role.active) ...role.permissions,
        },
      );
    }, name: '_myRightsInProvider');
