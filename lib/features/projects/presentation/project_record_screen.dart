// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S1) -- one project (`/money/projects/:id`), a record of the Sales
// projects table: beside it on a large window, a page of its own below it.
// Its customer and period, which Edit project changes on the form it was
// created with, its figures and its entries. Each change is the server's: the
// page reads the book again after it, and a refusal is said, never shown as
// done.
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
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/kit/record_pane_bar.dart';
import '../../../core/ui/open_modal.dart';
import '../../money/presentation/invoicing/invoicing_customer_actions.dart' show invoicesPath;
import '../../money/presentation/screens/purchases_desk.dart' show purchaseDocPath;
import '../../money/providers/purchase_providers.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../domain/project_draft.dart';
import '../domain/project_rules.dart';
import '../providers/project_providers.dart';
import 'project_detail.dart';
import 'project_editor.dart';
import 'project_words.dart';
import 'projects_pages.dart';

/// The project [projectId] of the current workspace.
class ProjectRecordScreen extends ConsumerStatefulWidget {
  const ProjectRecordScreen({super.key, required this.projectId, this.onClose});

  final String projectId;

  /// Set when the project stands beside the projects table: its close.
  final VoidCallback? onClose;

  @override
  ConsumerState<ProjectRecordScreen> createState() => _ProjectRecordScreenState();
}

class _ProjectRecordScreenState extends ConsumerState<ProjectRecordScreen> {
  bool _busy = false;

  /// The workspace shown now.
  String? get _space => ref.read(currentWorkspaceProvider).value?.id;

  /// Runs [action] on workspace [w] once at a time, while [w] is still the
  /// one shown.
  Future<void> _busyWith(String w, Future<void> Function() action) async {
    if (_busy || _space != w) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _guarded(String what, Future<void> Function() action) => runGuarded(
    context,
    domain: 'projects',
    message: 'project $what failed',
    errorText: context.l10n.projectsChangeRefused,
    action: action,
  );

  void _reread(String w) => ref.invalidate(projectBookProvider(w));

  Future<void> _bill(String w, ProjectEntry entry) => _busyWith(w, () async {
    final repo = ref.read(projectActionsProvider);
    if (!await _guarded('bill', () => repo.bill(w, entry))) return;
    if (!mounted) return;
    ref.invalidate(purchasesProvider(w));
    _reread(w);
  });

  Future<void> _remove(String w, ProjectEntry entry) async {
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
    await _busyWith(w, () async {
      final repo = ref.read(projectActionsProvider);
      if (!await _guarded('remove', () => repo.remove(w, entry))) return;
      if (mounted) _reread(w);
    });
  }

  /// Opens the sales draft of [entry]: the issued invoice once there is one,
  /// else the invoice editor over the draft.
  Future<void> _openDraft(String w, ProjectEntry entry) => _busyWith(w, () async {
    final repo = ref.read(projectActionsProvider);
    ProjectDraftOpening? draft;
    final done = await runGuarded(
      context,
      domain: 'projects',
      message: 'project draft failed',
      errorText: context.l10n.projectsDraftUnavailable,
      action: () async => draft = await repo.draft(w, entry),
    );
    final opening = draft;
    if (!done || opening == null || !mounted || _space != w) return;
    if (opening.issued case final issued?) {
      await context.push<void>('$invoicesPath/$issued');
    } else {
      await projectDraftPage.open<void>(context, opening.draft);
    }
  });

  /// #5012 (S3) -- puts the open time and sales of [project] into one sales draft and opens it in the invoice editor;
  /// a refusal is said and nothing opens.
  Future<void> _invoice(String w, Project project) => _busyWith(w, () async {
    final repo = ref.read(projectActionsProvider);
    ProjectDraftOpening? draft;
    if (!await _guarded('invoice', () async => draft = await repo.invoice(w, project.id))) return;
    final opening = draft;
    if (opening == null || !mounted) return;
    ref.invalidate(purchasesProvider(w));
    _reread(w);
    if (_space != w) return;
    await projectDraftPage.open<void>(context, opening.draft);
  });

  /// Opens the editor of [kind] on [project]; [event] is the scheduled event
  /// that becomes time; [change] changes the project on the form it was
  /// created with.
  Future<void> _edit(
    String w,
    ProjectKind kind,
    ProjectEditorScope scope,
    Project project, {
    ProjectEntry? event,
    bool change = false,
  }) async {
    if (_busy || _space != w) return;
    final today = projectToday(ref.read(businessCalendarProvider), ref.read(clockProvider).now());
    final request = ProjectEditorRequest(
      workspaceId: w,
      kind: kind,
      day: change ? DateTime.parse(project.starts) : projectEditorDay(kind, today, project),
      scope: scope,
      event: event,
      project: change ? project : null,
    );
    await openProjectEditor(context, request);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final w = ref.watch(currentWorkspaceProvider).value?.id;
    final read = w == null ? null : ref.watch(projectBookProvider(w));
    // #4414 kept: the bar names what was read; the failure is drawn by AsyncReadBody
    final project = read == null || read.hasError ? null : read.value?.project(widget.projectId);
    final title = project?.title ?? l10n.projectsKindProject;
    return Scaffold(
      appBar: switch (widget.onClose) {
        // beside the projects table: the project's own header and its close
        final close? => recordPaneBar(context, title: title, onClose: close),
        null => pageBar(context, title: title),
      },
      body: w == null || read == null
          ? const SizedBox.shrink()
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kReadingColumnWidth),
                child: AsyncReadBody<ProjectBook>(
                  value: read,
                  onRetry: () => _reread(w),
                  retryKey: const ValueKey('projects-retry'),
                  refusal: (error) =>
                      classifyReadFailure(error) == ReadFailure.transient ? null : l10n.projectsUnavailable,
                  data: (book) => _content(w, book),
                ),
              ),
            ),
    );
  }

  Widget _content(String w, ProjectBook book) {
    final l10n = context.l10n;
    final project = book.project(widget.projectId);
    if (project == null) {
      return Padding(
        padding: AppSpacing.mdAll,
        child: Text(l10n.projectsGone, key: const ValueKey('project-gone')),
      );
    }
    final contacts = watchProjectContacts(ref, w);
    void edit(ProjectKind kind, {ProjectEntry? event}) => _edit(w, kind, ProjectEditorScope(book: book, contacts: contacts, active: project.id), project, event: event);
    return AbsorbPointer(
      absorbing: _busy,
      child: ListView(
        padding: AppSpacing.mdAll,
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (contacts.partial) Text(l10n.projectsContactsPartial),
          ProjectDetail(
            project: project,
            entries: book.entriesOf(project.id),
            contacts: contacts,
            onAdd: edit,
            onInvoice: () => _invoice(w, project),
            onEdit: () => _edit(w, ProjectKind.project, ProjectEditorScope(book: book, contacts: contacts, active: project.id), project, change: true),
            actions: ProjectEntryActions(
              logTime: (e) => edit(ProjectKind.time, event: e),
              bill: (e) => _bill(w, e),
              remove: (e) => _remove(w, e),
              openDraft: (e) => _openDraft(w, e),
              openBill: (e) => context.push('$purchaseDocPath/${e.bill}'),
            ),
          ),
        ],
      ),
    );
  }
}
