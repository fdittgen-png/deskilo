// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../money/domain/customer_order.dart';
import '../../money/providers/customer_order_providers.dart';
import '../../workspace/providers/operation_context_providers.dart';
import '../application/project_actions.dart';
import '../application/project_refusal.dart' show projectDocumentsClosed;
import '../data/project_command.dart';
import '../data/project_repository.dart';
import '../domain/project.dart';
import '../domain/project_document.dart';
import '../domain/project_overview.dart';

export '../data/project_command.dart' show ProjectCommand, ProjectRow;

/// The projects door of the selected workspace's server; the Demo answers it
/// from memory.
final projectCommandProvider = Provider<ProjectCommand>((ref) {
  final client = ref.watch(selectedWorkspaceClientProvider);
  return (w, op, data) async => await client.rpc<ProjectRow>(
    'project_work_v1',
    params: {'w': w, 'op': op, 'data': data},
  );
});

final _projectRepositoryProvider = Provider<ProjectRepository>(
  (ref) => ProjectRepository(ref.watch(projectCommandProvider)),
);

/// The projects and entries of one workspace.
final projectBookProvider = FutureProvider.autoDispose
    .family<ProjectBook, String>(
      (ref, workspace) => ref.watch(_projectRepositoryProvider).book(workspace),
      name: 'projectBookProvider',
    );

/// Where one project stands: a read of its own, so that its figures can fail and be asked for again beside the names and
/// the entries.
final projectOverviewProvider = FutureProvider.autoDispose.family<ProjectOverview, ({String workspaceId, String project})>(
  (ref, key) => ref.watch(_projectRepositoryProvider).overview(key.workspaceId, key.project),
  name: 'projectOverviewProvider',
);

/// The documents of one project: a read of its own, so that it can fail and be asked for again beside the figures. None for
/// a person who may not see them and on a server that does not know them, which is no fault to speak of.
final projectDocumentsProvider = FutureProvider.autoDispose
    .family<ProjectDocuments, ({String workspaceId, String project})>((ref, key) async {
      try {
        return await ref.watch(_projectRepositoryProvider).documents(key.workspaceId, key.project);
      } on Object catch (error, stack) {
        if (!projectDocumentsClosed(error)) Error.throwWithStackTrace(error, stack);
        return ProjectDocuments.none;
      }
    }, name: 'projectDocumentsProvider');

/// The orders of one project that are invoiced already. A read of its own and not the list of the orders page: a person
/// who narrowed that list to another kind of order would hear of none here.
final projectOrdersInvoicedProvider = FutureProvider.autoDispose
    .family<List<CustomerOrder>, ({String workspaceId, String project})>((ref, key) async {
      final list = await ref.watch(customerOrderRepositoryProvider).orders(key.workspaceId, type: OrderType.project);
      return [
        for (final order in list.orders)
          if (order.projectId == key.project && order.invoice != null) order,
      ];
    }, retry: (_, _) => null, name: 'projectOrdersInvoicedProvider');

/// What a person does with the projects.
final projectActionsProvider = Provider<ProjectActions>(
  (ref) => ProjectActions(ref.watch(_projectRepositoryProvider)),
);
