// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects of one workspace: the list, or one open project with its
// entries. Each change is the server's: the page reads the book again after
// it, and a refusal is said, never shown as done.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/cache/read_failure.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/open_modal.dart';
import '../../money/presentation/invoicing/invoicing_customer_actions.dart'
    show invoicesPath;
import '../../money/presentation/screens/purchases_desk.dart'
    show purchaseDocPath;
import '../../money/providers/billing_customer_providers.dart';
import '../../money/providers/purchase_providers.dart';
import '../../money/providers/supplier_providers.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../domain/project_draft.dart';
import '../domain/project_rules.dart';
import '../providers/project_providers.dart';
import 'project_detail.dart';
import 'project_editor.dart';
import 'project_list.dart';
import 'project_words.dart';
import 'projects_pages.dart';

/// The projects of [workspaceId], opened from the projects button; under a
/// calendar [day], new records start on that day and its scheduled entries
/// are listed.
class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key, required this.workspaceId, this.day});

  final String workspaceId;
  final DateTime? day;

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  String? _active;
  bool _busy = false;

  String get _w => widget.workspaceId;

  /// The page still shows the workspace it was opened for.
  bool get _current => ref.read(currentWorkspaceProvider).value?.id == _w;

  /// Runs [action] once at a time while the page's workspace is current;
  /// [action] answers whether it succeeded.
  Future<void> _busyWith(Future<void> Function() action) async {
    if (_busy || !_current) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _guarded(String what, Future<void> Function() action) =>
      runGuarded(
        context,
        domain: 'projects',
        message: 'project $what failed',
        errorText: context.l10n.projectsChangeRefused,
        action: action,
      );

  void _reread() => ref.invalidate(projectBookProvider(_w));

  Future<void> _bill(ProjectEntry entry) => _busyWith(() async {
    final repo = ref.read(projectActionsProvider);
    if (!await _guarded('bill', () => repo.bill(_w, entry))) return;
    if (!mounted) return;
    ref.invalidate(purchasesProvider(_w));
    _reread();
  });

  Future<void> _remove(ProjectEntry entry) async {
    final l10n = context.l10n;
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.projectsRemoveEntryTitle),
        actions: [
          TextButton(
            key: const ValueKey('project-remove-confirm'),
            onPressed: () => Navigator.pop(c, true),
            child: Text(l10n.projectsRemove),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _busyWith(() async {
      final repo = ref.read(projectActionsProvider);
      if (!await _guarded('remove', () => repo.remove(_w, entry))) return;
      if (mounted) _reread();
    });
  }

  /// Opens the sales draft of [entry]: the issued invoice once there is one,
  /// else the invoice editor over the draft.
  Future<void> _openDraft(ProjectEntry entry) => _busyWith(() async {
    final repo = ref.read(projectActionsProvider);
    ProjectDraftOpening? draft;
    final done = await runGuarded(
      context,
      domain: 'projects',
      message: 'project draft failed',
      errorText: context.l10n.projectsDraftUnavailable,
      action: () async => draft = await repo.draft(_w, entry),
    );
    final opening = draft;
    if (!done || opening == null || !mounted || !_current) return;
    if (opening.issued case final issued?) {
      await context.push<void>('$invoicesPath/$issued');
    } else {
      await projectDraftPage.open<void>(context, opening.draft);
    }
  });

  /// Opens the editor of [kind]; [event] is the scheduled event that becomes
  /// time; [project] the project changed on the form it was created with.
  Future<void> _edit(
    ProjectKind kind,
    ProjectBook book,
    ProjectContacts contacts, {
    ProjectEntry? event,
    Project? project,
  }) async {
    if (_busy || !_current) return;
    final today = projectToday(ref.read(businessCalendarProvider), ref.read(clockProvider).now());
    final request = ProjectEditorRequest(
      workspaceId: _w,
      kind: kind,
      day: project == null
          ? projectEditorDay(kind, widget.day ?? today, book.project(_active))
          : DateTime.parse(project.starts),
      scope: ProjectEditorScope(
        book: book,
        contacts: contacts,
        active: _active,
      ),
      event: event,
      project: project,
    );
    final filed = await openProjectEditor(context, request);
    if (!filed || !mounted) return;
    final id = request.id;
    if (kind == ProjectKind.project) setState(() => _active = id);
  }

  @override
  Widget build(BuildContext context) {
    final space = ref.watch(currentWorkspaceProvider).value;
    if (space?.id != _w) {
      return const Scaffold(
        body: Center(child: BackButton(key: ValueKey('projects-back'))),
      );
    }
    final l10n = context.l10n;
    final customers = ref.watch(billingCustomersProvider(_w));
    final vendors = ref.watch(suppliersProvider(_w));
    final contacts = ProjectContacts(
      customers: {
        for (final c in [...?customers.value])
          if (!c.archived) c.subjectId: c.displayName,
      },
      suppliers: {
        for (final s in [...?vendors.value])
          if (s.isActive) s.id: s.name,
      },
      // #4414 kept: names are optional on this page; it says some are missing
      partial: customers.hasError || vendors.hasError,
    );
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.projectsTitle(space!.currencyCode),
        actions: [
          IconButton(
            key: const ValueKey('projects-refresh'),
            tooltip: l10n.projectsRefresh,
            onPressed: _reread,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kReadingColumnWidth),
          child: AsyncReadBody<ProjectBook>(
            value: ref.watch(projectBookProvider(_w)),
            onRetry: _reread,
            retryKey: const ValueKey('projects-retry'),
            refusal: (error) =>
                classifyReadFailure(error) == ReadFailure.transient
                ? null
                : l10n.projectsUnavailable,
            data: (book) => _content(book, contacts),
          ),
        ),
      ),
    );
  }

  Widget _content(ProjectBook book, ProjectContacts contacts) {
    final l10n = context.l10n;
    final project = book.project(_active);
    final day = widget.day;
    void edit(ProjectKind kind, {ProjectEntry? event}) =>
        _edit(kind, book, contacts, event: event);
    return AbsorbPointer(
      absorbing: _busy,
      child: ListView(
        padding: AppSpacing.mdAll,
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (contacts.partial) Text(l10n.projectsContactsPartial),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              FilledButton.icon(
                key: const ValueKey('projects-new'),
                onPressed: () => edit(ProjectKind.project),
                icon: const Icon(Icons.add),
                label: Text(l10n.projectsNew),
              ),
              OutlinedButton(
                key: const ValueKey('projects-schedule-event'),
                onPressed: () => edit(ProjectKind.event),
                child: Text(l10n.projectsScheduleEvent),
              ),
              if (project != null)
                TextButton(
                  key: const ValueKey('projects-all'),
                  onPressed: () => setState(() => _active = null),
                  child: Text(l10n.projectsAll),
                ),
            ],
          ),
          if (project == null)
            ProjectList(
              book: book,
              customers: contacts.customers,
              day: day,
              onOpen: (id) => setState(() => _active = id),
            )
          else ...[
            const FormGap.large(),
            ProjectDetail(
              project: project,
              entries: book.entriesOf(project.id),
              contacts: contacts,
              onAdd: edit,
              onEdit: () => _edit(
                ProjectKind.project,
                book,
                contacts,
                project: project,
              ),
              actions: ProjectEntryActions(
                logTime: (e) => edit(ProjectKind.time, event: e),
                bill: _bill,
                remove: _remove,
                openDraft: _openDraft,
                openBill: (e) => context.push('$purchaseDocPath/${e.bill}'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
