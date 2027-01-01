// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S1) -- the projects of the business in Sales (`/money/projects`),
// beside the quotes and the orders and drawn like them: a records table
// (project, customer, category, period; cards on a phone) with its filter, and
// a project opened at its address, beside the table on a large window, a page
// of its own below it. A list that could not be read says so, with Try again:
// it is never shown as "no projects". New project and Schedule event open the
// project editor; each change is the server's.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/read_failure.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/list_detail_route.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/storage/pane_width_store.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/kit/list_detail_scaffold.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../domain/project_rules.dart';
import '../providers/project_providers.dart';
import 'project_contacts.dart';
import 'project_editor.dart';
import 'project_record_screen.dart';
import 'project_words.dart';

/// The projects of the current workspace, in Sales.
class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key, this.addFirst = false});

  /// The page opens with the form of a new project already asked, once its book is read.
  final bool addFirst;

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  /// Whether the form the address asks for is still to be opened: it opens once, whatever the page reads later.
  late bool _toAdd = widget.addFirst;

  /// Opens the editor of a new [kind] over [book]; a new project filed opens
  /// at its address.
  Future<void> _create(String workspaceId, ProjectKind kind, ProjectBook book) async {
    final today = projectToday(ref.read(businessCalendarProvider), ref.read(clockProvider).now());
    final request = ProjectEditorRequest(
      workspaceId: workspaceId,
      kind: kind,
      day: projectEditorDay(kind, today, null),
      scope: ProjectEditorScope(book: book),
    );
    final filed = await openProjectEditor(context, request);
    if (!filed || !mounted || kind != ProjectKind.project) return;
    openRecord(context, Routes.moneyProjects, request.id);
  }

  /// Asks for the new project the address names, after this frame.
  void _addOnce(String workspaceId, ProjectBook book) {
    _toAdd = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_create(workspaceId, ProjectKind.project, book));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final w = ref.watch(currentWorkspaceProvider).value?.id;
    // the doors open on a book that was read: a new record is checked against it
    final book = w == null ? null : ref.watch(projectListProvider(w)).value;
    final contacts = w == null ? null : watchProjectContacts(ref, w);
    void create(ProjectKind kind) => unawaited(_create(w!, kind, book!));
    if (_toAdd && w != null && book != null) _addOnce(w, book);
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.projectsMenu,
        actions: [
          if (w != null) ...[
            IconButton(
              key: const ValueKey('projects-refresh'),
              tooltip: l10n.projectsRefresh,
              onPressed: () => readProjectsAgain(ref, w),
              icon: const Icon(Icons.refresh),
            ),
            pageBarAction(
              key: const ValueKey('projects-new'),
              label: l10n.projectsNew,
              onPressed: book == null ? null : () => create(ProjectKind.project),
            ),
          ],
        ],
      ),
      body: w == null || contacts == null
          ? const SizedBox.shrink()
          : OpenRecord(
              listPath: Routes.moneyProjects,
              builder: (context, id) => ListDetailScaffold(
                id: 'projects',
                paneStore: ref.watch(paneWidthStoreProvider),
                list: _Body(
                  workspaceId: w,
                  contacts: contacts,
                  onNewEvent: book == null ? null : () => create(ProjectKind.event),
                ),
                selected: recordBesideList(context) ? id : null,
                onClose: () => closeRecord(context, Routes.moneyProjects),
                onMove: (id) => moveToRecord(context, Routes.moneyProjects, id),
                detail: (context, id) => ProjectRecordScreen(
                  key: ValueKey('project-record-$id'),
                  projectId: id,
                  onClose: () => closeRecord(context, Routes.moneyProjects),
                ),
              ),
            ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.workspaceId, required this.contacts, required this.onNewEvent});

  final String workspaceId;
  final ProjectContacts contacts;

  /// Plans an event on one of the projects; null until they were read.
  final VoidCallback? onNewEvent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(projectListProvider(workspaceId));
    final error = read.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // worded, and over the list rather than in the bar, where a phone has no room for a second name
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.sm, top: AppSpacing.xs),
            child: TextButton.icon(
              key: const ValueKey('projects-schedule-event'),
              onPressed: onNewEvent,
              icon: const Icon(Icons.event_outlined),
              label: Text(l10n.projectsScheduleEvent),
            ),
          ),
        ),
        if (contacts.partial)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(l10n.projectsContactsPartial),
          ),
        Expanded(
          child: read.hasError && !read.hasValue && error != null
              ? Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: ReadFailureBanner(
                    error: error,
                    refusal: classifyReadFailure(error) == ReadFailure.transient ? null : l10n.projectsUnavailable,
                    retryKey: const ValueKey('projects-retry'),
                    onRetry: () => ref.invalidate(projectListProvider(workspaceId)),
                  ),
                )
              : _ProjectsTable(
                  // empty-ok: the table shows loading while the book is not read
                  projects: read.value?.projects ?? const <Project>[],
                  state: read.hasValue ? RecordsState.ready : RecordsState.loading,
                  contacts: contacts,
                ),
        ),
      ],
    );
  }
}

class _ProjectsTable extends StatelessWidget {
  const _ProjectsTable({required this.projects, required this.state, required this.contacts});

  final List<Project> projects;
  final RecordsState state;

  final ProjectContacts contacts;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    String customer(Project p) => projectCustomerText(l10n, p, contacts.customers);
    return RecordsTable<Project>(
      tableId: 'projects',
      rows: projects,
      state: state,
      keyOf: (p) => p.id,
      searchText: (p) => '${p.title} ${customer(p)} ${p.category}',
      onOpen: (p) => openRecord(context, Routes.moneyProjects, p.id),
      empty: EmptyState(
        key: const ValueKey('projects-empty'),
        icon: Icons.work_outline,
        title: l10n.projectsEmpty,
      ),
      columns: [
        RecordColumn(
          id: 'project',
          label: l10n.projectsKindProject,
          flex: 4,
          hideable: false,
          sortKey: (p) => p.title,
          cell: (context, p) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(p.title, overflow: TextOverflow.ellipsis),
              if (projectClosedText(l10n, format, p) case final closed?)
                Text(closed, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        RecordColumn(
          id: 'customer',
          label: l10n.invoicingColCustomer,
          rank: 0,
          flex: 4,
          sortKey: customer,
          cell: (_, p) => Text(customer(p), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'category',
          label: l10n.servicesCategory,
          rank: 2,
          flex: 3,
          sortKey: (p) => p.category,
          cell: (_, p) => Text(p.category, overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'period',
          label: l10n.projectsColPeriod,
          kind: RecordColumnKind.date,
          rank: 1,
          staysBeside: false,
          flex: 3,
          sortKey: (p) => p.starts,
          cell: (_, p) => Text(projectPeriodText(l10n, format, p)),
        ),
      ],
      cardBuilder: (context, p) => ListTile(
        key: ValueKey('project-${p.id}'),
        leading: const Icon(Icons.folder_outlined),
        title: Text(p.title),
        subtitle: Text(projectSummary(l10n, format, p, contacts)),
      ),
    );
  }
}
