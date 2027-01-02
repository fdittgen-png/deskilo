// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../money/domain/customer_order.dart';
import '../../money/providers/customer_order_providers.dart';
import '../../money/providers/sales_list_providers.dart' show everyOrder;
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

/// The projects of one workspace, without their entries.
final projectListProvider = FutureProvider.autoDispose.family<ProjectBook, String>(
  (ref, workspace) => ref.watch(_projectRepositoryProvider).projects(workspace),
  name: 'projectListProvider',
);

/// The entries of one project, a read of their own: a change of one is no reason to read the projects again.
final projectWorkProvider = FutureProvider.autoDispose.family<ProjectBook, ({String workspaceId, String project})>(
  (ref, key) => ref.watch(_projectRepositoryProvider).work(key.workspaceId, key.project),
  name: 'projectWorkProvider',
);

/// The entries of all projects with an hour between two moments (the second not included), as a calendar shows them.
final projectDatedWorkProvider = FutureProvider.autoDispose
    .family<ProjectBook, ({String workspaceId, DateTime from, DateTime to})>(
      (ref, key) => ref.watch(_projectRepositoryProvider).dated(key.workspaceId, key.from, key.to),
      name: 'projectDatedWorkProvider',
    );

/// The projects with the entries of one of them, from the two reads; nothing is asked for here. A project the business does
/// not have has no entries to ask for: the projects alone say so.
final openProjectBookProvider = Provider.autoDispose
    .family<AsyncValue<ProjectBook>, ({String workspaceId, String project})>((ref, key) {
      final projects = ref.watch(projectListProvider(key.workspaceId));
      if (projects.value case final known? when known.project(key.project) == null) return projects;
      return projectsWithWork(projects, ref.watch(projectWorkProvider(key)));
    }, name: 'openProjectBookProvider');

/// [projects] with the entries of [work] once both were read. Until then, and while one of them is read again or failed, it
/// is as far as that one.
AsyncValue<ProjectBook> projectsWithWork(AsyncValue<ProjectBook> projects, AsyncValue<ProjectBook> work) {
  final known = projects.value, entries = work.value;
  if (known == null) return projects;
  if (entries == null) return work;
  return projects.hasError || projects.isLoading
      ? projects.whenData((known) => known.withWork(entries))
      : work.whenData(known.withWork);
}

/// Asks again for the projects of [workspace], and with them for the work of the one that is open beside the list.
void readProjectsAgain(WidgetRef ref, String workspace) => ref
  ..invalidate(projectListProvider(workspace))
  ..invalidate(projectWorkProvider);

/// Asks again for what of an open project could not be read; when nothing failed, for its entries and the projects.
void readOpenProjectAgain(WidgetRef ref, ({String workspaceId, String project}) key) {
  final listFailed = ref.read(projectListProvider(key.workspaceId)).hasError;
  final workFailed = ref.read(projectWorkProvider(key)).hasError;
  if (listFailed || !workFailed) ref.invalidate(projectListProvider(key.workspaceId));
  if (workFailed || !listFailed) ref.invalidate(projectWorkProvider(key));
}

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
    .family<List<CustomerOrderRow>, ({String workspaceId, String project})>((ref, key) async {
      final orders = ref.watch(customerOrderRepositoryProvider);
      final ofProject = await everyOrder(orders, key.workspaceId, SalesListQuery(projectId: key.project));
      return [for (final order in ofProject) if (order.invoice != null) order];
    }, retry: (_, _) => null, name: 'projectOrdersInvoicedProvider');

/// What a person does with the projects.
final projectActionsProvider = Provider<ProjectActions>(
  (ref) => ProjectActions(ref.watch(_projectRepositoryProvider)),
);
