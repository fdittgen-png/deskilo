// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reads and acts of a member's own time, over the projects' door.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/member_time_actions.dart';
import '../data/member_time_repository.dart';
import '../domain/member_time.dart';
import 'project_providers.dart';

final _repositoryProvider = Provider<MemberTimeRepository>(
  (ref) => MemberTimeRepository(ref.watch(projectCommandProvider)),
);

/// The person's projects, time and events in one workspace.
final memberTimeProvider = FutureProvider.autoDispose.family<MemberTimeBook, String>(
  (ref, workspace) => ref.watch(_repositoryProvider).mine(workspace),
  name: 'memberTimeProvider',
);

/// What the person does with their own time.
final memberTimeActionsProvider = Provider<MemberTimeActions>(
  (ref) => MemberTimeActions(ref.watch(_repositoryProvider)),
);

/// Whether the reader may put themselves on the team of a project and say what an hour of theirs is invoiced at: they invoice
/// the work of the business. Everybody else has to ask somebody who does.
final joinsProjectsProvider = Provider<bool>(
  (ref) =>
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices) &&
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.standaloneInvoicing),
);

/// Who can decide the time the reader records: the reader [alone], or the names of others and how many more there are.
typedef MemberTimeDeciders = ({bool alone, List<String> who, int more});

/// The [MemberTimeDeciders] the form names, filled in where the app knows the rule; null where nothing is to be said.
final memberTimeDecidersProvider = Provider<MemberTimeDeciders?>((_) => null);
