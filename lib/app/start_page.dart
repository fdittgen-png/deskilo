// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the business that is open starts for the person in it, once it is known. The rule itself is one function
// (shell/main_activities.dart, startPageFor); this file only says when its facts are read. Whoever sends a person into
// a business names no page: it goes to the bare address (kHomeAddress) and the router asks here.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/workspace/domain/member.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/providers/settings_providers.dart';
import '../features/workspace/providers/workspace_providers.dart';
import '../features/workspace/providers/workspace_roles_providers.dart';
import 'shell/main_activities.dart';
import 'shell/main_activity_device.dart';
import 'shell/main_activity_lead.dart';

/// The start page of the signed-in person in the business that is open; null until the business, its functions and the
/// person's rights in it are read, and for somebody who is not an active member of it.
final startPageProvider = Provider<String?>((ref) {
  // Read of this business: a value kept from the business before counts as not read.
  bool read(AsyncValue<Object?> value) => value.hasValue && !value.isReloading;
  if (!read(ref.watch(currentWorkspaceProvider)) || ref.watch(currentWorkspaceProvider).value == null) return null;
  final member = ref.watch(myMemberProvider);
  if (!read(member) || member.value?.status != MemberStatus.active) return null;
  if (!read(ref.watch(enabledFeaturesProvider))) return null;
  // A read of the roles that failed adds no rights and holds nobody up.
  // Who holds a role says nothing without what the role opens, so both are waited for.
  final holders = ref.watch(workspaceRoleAssignmentsProvider);
  final roles = ref.watch(workspaceRolesProvider);
  if ((holders.isLoading && !read(holders)) || (roles.isLoading && !read(roles))) return null;
  final features = ref.watch(enabledFeaturesSyncProvider);
  if (features.contains(WorkspaceFeature.mainActivitiesOrder)) {
    // The order the business or this device chose decides the page, so it is waited for where it counts.
    if (ref.watch(currentSettingsProvider).isLoading || ref.watch(deviceFirstActivityProvider).isLoading) return null;
  }
  return startPageFor(features, ref.watch(myPermissionsProvider), lead: ref.watch(mainActivityLeadProvider));
});
