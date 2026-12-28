// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the WhatsApp groups are given by the app: the server of the selected business, and what of the business a group can be for.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/backend/context_client_providers.dart' show selectedWorkspaceHostProvider;
import '../core/instance/instance_builder.dart' show InstanceAuthConfig;
import '../core/l10n/context_l10n.dart';
import '../core/trace/trace_logger.dart';
import '../core/ui/async_read_body.dart';
import '../features/directory/domain/messenger.dart' show MessageContextKind;
import '../features/directory/presentation/messenger/whatsapp_handover_strip.dart' show whatsappBackLink;
import '../features/directory/providers/conversation_link_providers.dart';
import '../features/members/data/supabase_whatsapp_groups.dart';
import '../features/members/domain/whatsapp_group.dart';
import '../features/members/presentation/widgets/class_whatsapp.dart';
import '../features/members/presentation/widgets/conversation_whatsapp.dart';
import '../features/members/presentation/widgets/whatsapp_groups_settings.dart';
import '../features/members/presentation/widgets/whatsapp_send_sheet.dart' show WhatsappSendingText;
import '../features/members/providers/whatsapp_group_providers.dart';
import '../features/money/domain/service_category.dart';
import '../features/money/domain/service_item.dart';
import '../features/money/providers/money_providers.dart';
import '../features/money/providers/service_category_providers.dart';
import '../features/sessions/providers/class_whatsapp_place.dart';
import '../features/sessions/providers/session_course_providers.dart';
import '../features/sessions/providers/session_providers.dart' show sessionRoomsProvider;
import '../features/workspace/domain/site.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/domain/workspace_role.dart';
import '../features/workspace/providers/community_groups_list.dart';
import '../features/workspace/providers/conversation_whatsapp_places.dart';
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

/// The way to its WhatsApp group in a group conversation, and the choice of it in the details.
final Override conversationWhatsappFromApp = conversationWhatsappPlacesProvider.overrideWithValue((
  way: (conversationId, {required title, required newest}) => Consumer(
    builder: (context, ref, _) => switch (ref.watch(currentWorkspaceProvider).value?.id) {
      null => const SizedBox.shrink(),
      final workspaceId => ConversationWhatsappWay(
        workspaceId: workspaceId,
        conversationId: conversationId,
        title: title,
        // a notice of the system and a message without words have nothing to take along
        newest: [
          for (final note in newest.reversed)
            if (note.notice == null && note.body.trim().isNotEmpty) note.id,
        ],
        link: (ref) => _backLink(ref, conversationId),
      ),
    },
  ),
  choice: (conversationId) => ConversationWhatsappChoice(conversationId: conversationId),
));

/// The address of a conversation of the selected business; empty when nobody can say on which installation it is.
Future<String> _backLink(WidgetRef ref, String conversationId) async {
  final selected = ref.read(selectedWorkspaceHostProvider);
  final here = ref.read(currentWorkspaceProvider).value?.id;
  final place = (
    kind: MessageContextKind.space,
    id: conversationId,
    source: selected != null && selected.workspaceId == here ? selected.source : '',
  );
  try {
    return whatsappBackLink(place, await readForTap(ref, conversationInstallationProvider(place.source).future));
  } on Object catch (e, st) {
    TraceLogger.instance.warn('messages', 'whatsapp link without its installation', error: e, stackTrace: st);
    return '';
  }
}

/// The WhatsApp groups of a class on the page of it, and the way to send word of it.
final Override classWhatsappFromApp = classWhatsappPlaceProvider.overrideWithValue(_ClassWhatsappHere.new);

/// The groups of the class [of] in the open business; whoever may change a class can send word of it as well.
class _ClassWhatsappHere extends ConsumerWidget {
  const _ClassWhatsappHere(this.of);

  final ClassForWhatsapp of;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    if (workspaceId == null || !ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.whatsappIntegration)) return const SizedBox.shrink();
    final services = ref.watch(allServicesProvider);
    if (services case AsyncError(:final error) when !services.hasValue) {
      return ReadFailureBanner(
        error: error,
        retryKey: const ValueKey('class-whatsapp-services-again'),
        onRetry: () => ref.invalidate(allServicesProvider),
      );
    }
    final service = services.value?.where((service) => service.id == of.serviceId).firstOrNull;
    if (service == null) return const SizedBox.shrink();
    final held = ref.watch(myPermissionsProvider);
    final room = of.roomName.isNotEmpty || of.roomId.isEmpty
        ? of.roomName
        // empty-ok: a room that cannot be read is left out of the text, which the person reads before it goes
        : ref.watch(sessionRoomsProvider(workspaceId)).value?.where((room) => room.id == of.roomId).firstOrNull?.name ?? '';
    return ClassWhatsapp(
      workspaceId: workspaceId,
      subjects: [
        if (of.courseId case final course?) (kind: WhatsappAudienceKind.course, id: course),
        (kind: WhatsappAudienceKind.classOf, id: service.id),
        if (service.categoryId.isNotEmpty) (kind: WhatsappAudienceKind.activity, id: service.categoryId),
      ],
      texts: held.contains(WorkspacePermission.manageServices) || held.contains(WorkspacePermission.manageReservations)
          ? _wordsOf(context, [service.name, of.when, if (room.isNotEmpty) room].join(', '))
          : const [],
      // the address says no installation, so a business of another one has none
      link: ref.watch(selectedWorkspaceHostProvider) == null ? '${InstanceAuthConfig.siteUrl}#${of.page}' : '',
    );
  }

  /// The ways to tell of [what], the one that is true now first.
  List<WhatsappSendingText> _wordsOf(BuildContext context, String what) {
    final l10n = context.l10n;
    final cancelled = (label: l10n.whatsappClassCancelled, about: l10n.whatsappClassCancelledText(what));
    return [
      if (of.gone) cancelled,
      (label: l10n.whatsappClassPlanned, about: what),
      (label: l10n.whatsappClassChanged, about: l10n.whatsappClassChangedText(what)),
      if (!of.gone) cancelled,
    ];
  }
}
