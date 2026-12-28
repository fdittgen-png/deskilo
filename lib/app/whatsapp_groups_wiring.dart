// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the WhatsApp groups are given by the app: the server of the selected business, and what of the business a group can be for.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/members/data/supabase_whatsapp_groups.dart';
import '../features/members/domain/whatsapp_group.dart';
import '../features/members/presentation/widgets/whatsapp_groups_settings.dart';
import '../features/members/providers/whatsapp_group_providers.dart';
import '../features/money/domain/service_category.dart';
import '../features/money/domain/service_item.dart';
import '../features/money/providers/money_providers.dart';
import '../features/money/providers/service_category_providers.dart';
import '../features/sessions/providers/session_course_providers.dart';
import '../features/workspace/domain/site.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_role.dart';
import '../features/workspace/providers/community_groups_list.dart';
import '../features/workspace/providers/workspace_providers.dart';
import '../features/workspace/providers/workspace_roles_providers.dart';

/// The live groups, on the selected business's client (main.dart).
final Override whatsappGroupsFromApp = whatsappGroupRepositoryProvider.overrideWith(
  (ref) => SupabaseWhatsappGroups(ref.watch(selectedWorkspaceClientProvider)),
);

/// The list in the settings of the community.
final Override whatsappGroupsListFromApp = communityGroupsListProvider.overrideWithValue(
  ({required workspaceId, required help, required afterChange}) =>
      WhatsappGroupsSettings(workspaceId: workspaceId, help: help, onChanged: afterChange),
);

/// What a group can be for, read where each of it is kept; of a function that is off there is nothing to choose. Everything is asked
/// before the first answer is waited for.
final Override whatsappAudienceChoicesFromApp = whatsappAudienceChoicesProvider.overrideWith((ref, of) async {
  final features = ref.watch(enabledFeaturesSyncProvider);
  final sessions = features.contains(WorkspaceFeature.sessions);
  final services = sessions ? ref.watch(servicesProvider.future) : Future.value(const <ServiceItem>[]);
  final categories = sessions ? ref.watch(serviceCategoriesProvider(of.workspaceId).future) : Future.value(const <ServiceCategory>[]);
  final courses = sessions ? ref.watch(sessionCoursesProvider((workspaceId: of.workspaceId, memberId: null)).future) : Future.value(const <SessionCourse>[]);
  final roles = features.contains(WorkspaceFeature.customRoles) ? ref.watch(workspaceRolesProvider.future) : Future.value(const <WorkspaceRole>[]);
  final sites = features.contains(WorkspaceFeature.multiSite) ? ref.watch(sitesProvider.future) : Future.value(const <Site>[]);
  // the first of them that fails is the failure of the whole
  await Future.wait<Object>([services, categories, courses, roles, sites]);
  final classes = [for (final service in await services) if (service.active && service.session != ServiceSessionFacts.none) service];
  final used = {for (final service in classes) service.categoryId};
  return {
    WhatsappAudienceKind.roles: [for (final role in await roles) if (role.active && !role.builtin) (id: role.id, name: role.nameIn(of.language))],
    WhatsappAudienceKind.activity: [for (final category in await categories) if (used.contains(category.id)) (id: category.id, name: category.label)],
    WhatsappAudienceKind.classOf: [for (final service in classes) (id: service.id, name: service.name)],
    WhatsappAudienceKind.course: [for (final course in await courses) (id: course.id, name: course.title)],
    WhatsappAudienceKind.site: [for (final site in await sites) (id: site.id, name: site.name)],
  };
});
