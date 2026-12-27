// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person's rights in ONE business hang on, by the id of that business and never by the one that happens to be open:
// their membership, the notice, and the server that holds it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/context_client_providers.dart';
import '../../auth/providers/auth_providers.dart';
import '../../calendar/domain/calendar_repository.dart';
import '../../calendar/providers/calendar_providers.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/privacy_notice.dart';
import '../domain/profile_repository.dart';
import 'profile_providers.dart';

/// Whether the business [id] has to be asked on the person's own installation although the open one lives on another, which
/// everything that follows the open business talks to.
bool _besideAConnectedOne(Ref ref, String id) {
  final host = ref.watch(selectedWorkspaceHostProvider);
  return host != null && host.workspaceId != id;
}

/// Where the notice of a business is read and acknowledged and requests to it are filed: the installation that holds it.
final businessProfileRepositoryProvider = Provider.autoDispose.family<ProfileRepository, String>(
  (ref, id) => _besideAConnectedOne(ref, id)
      ? ref.watch(profileRepositoryProvider)
      : ref.watch(memberProfileRepositoryProvider),
  name: 'businessProfileRepositoryProvider',
);

/// Where the person's data in a business is erased: the installation that holds it.
final businessErasureRepositoryProvider = Provider.autoDispose.family<CalendarRepository, String>(
  (ref, id) => _besideAConnectedOne(ref, id)
      ? ref.watch(homeCalendarRepositoryProvider)
      : ref.watch(calendarRepositoryProvider),
  name: 'businessErasureRepositoryProvider',
);

/// The person's own membership of a business; null where they have none.
final myMemberOfProvider = FutureProvider.autoDispose.family<Member?, String>((ref, id) async {
  // the open business may live on a connected installation, which the list of memberships does not name
  final open = ref.watch(currentWorkspaceProvider.select((read) => read.value?.id));
  if (open == id) return ref.watch(myMemberProvider.future);
  final mine = await ref.watch(myMembershipsProvider.future);
  return mine.where((member) => member.workspaceId == id).firstOrNull;
}, name: 'myMemberOfProvider');

/// The notices that apply to the person in a business: its own beside the one of the installation.
final businessNoticesProvider = FutureProvider.autoDispose.family<PrivacyNotices, String>((ref, id) async {
  if (ref.watch(authStateProvider).value == null) return PrivacyNotices.none;
  return ref.watch(businessProfileRepositoryProvider(id)).fetchPrivacyNotices(id);
}, name: 'businessNoticesProvider');
