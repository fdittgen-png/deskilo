// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 — the admin commands on one member, over the workspace's repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/open_requests_provider.dart';
import '../application/member_admin_commands.dart';
import '../domain/member.dart';
import '../domain/member_actions.dart';
import 'workspace_providers.dart';

final memberAdminCommandsProvider = Provider<MemberAdminCommands>(
  (ref) => MemberAdminCommands(ref.watch(workspaceRepositoryProvider), ref.watch(openRequestsProvider)),
);

/// What decides on the actions offered for one member, gathered here for every surface: a page watches it and follows a
/// role or a switch that changes, a sheet reads it as it opens.
final memberActionFactsProvider = Provider.autoDispose.family<MemberActionFacts, Member>(
  (ref, member) => MemberActionFacts(
    member: member,
    me: ref.watch(myMemberProvider).value,
    rights: ref.watch(myPermissionsProvider),
    features: ref.watch(enabledFeaturesSyncProvider),
  ),
  name: 'memberActionFactsProvider',
);
