// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S1) -- one project (`/money/projects/:id`), a record of the Sales
// projects table: beside it on a large window, a page of its own below it.
// Three parts, the open one in the address: where it stands (Overview), what
// was done and planned (Work), and who does it (Team). The names and entries
// come from the book, the figures from a read of their own, so that either
// can fail and be asked for again while the other stands. Each change is the
// server's: the page reads both again after it, and a refusal is said, never
// shown as done.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/cache/read_failure.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/list_detail_route.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/kept_unless_refused.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/refusal_action.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/app_tab_bar.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../core/ui/kit/bar_title.dart';
import '../../../core/ui/kit/form_scroll.dart' show PageTraversalPolicy;
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/kit/record_pane_bar.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/presentation/screens/purchases_desk.dart' show purchaseDocPath;
import '../../money/presentation/widgets/purchase_order_sheet.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/project_actions.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../domain/project_dates.dart' show projectDay;
import '../domain/project_draft.dart';
import '../domain/project_invoice_choice.dart';
import '../domain/project_overview.dart';
import '../domain/project_rules.dart';
import '../providers/project_name_reads.dart';
import '../providers/project_providers.dart';
import 'project_assign.dart';
import 'project_contacts.dart';
import 'project_documents.dart';
import 'project_editor.dart';
import 'project_entry_card.dart' show confirmEntryRemoval, projectBookingOpener;
import 'project_figures.dart';
import 'project_invoice_task.dart';
import 'project_orders.dart';
import 'project_overview_head.dart';
import 'project_parts.dart';
import 'project_people_shown.dart';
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

class _ProjectRecordScreenState extends ConsumerState<ProjectRecordScreen> with SingleTickerProviderStateMixin {
  bool _busy = false;

  /// The open part; it follows the address, and the address follows a tab the person opens.
  late final TabController _tabs;

  /// The part the address named last; null until it was read.
  ProjectTab? _named;

  /// Whether the project stands beside the projects table.
  bool get _beside => widget.onClose != null;

  /// The part the address names now.
  ProjectTab get _asked => ProjectTab.of(recordQuery(context, ProjectTab.key, beside: _beside));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_named != null) return;
    final asked = _named = _asked;
    _tabs = TabController(length: ProjectTab.values.length, initialIndex: asked.index, vsync: this)
      ..addListener(_nameOpenPart);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  /// Writes the part the person opened into the address.
  void _nameOpenPart() {
    final open = ProjectTab.values[_tabs.index];
    if (open != _asked) setRecordQuery(context, ProjectTab.key, open.word, beside: _beside);
  }

  /// Opens the part the address names once it names another one than before. An address that did not follow a tab yet is
  /// the one of before and moves nothing.
  void _followAddress() {
    final asked = _asked;
    if (asked == _named) return;
    _named = asked;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _tabs.index != asked.index) _tabs.index = asked.index;
    });
  }

  /// The request for an invoice whose answer did not come yet: the next press for the same work asks for the same draft.
  final _invoiceAsked = ProjectInvoiceRequest();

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

  /// Runs the write [action]; true when it is done. A failure is said, in [words] where they have some for it and a lost
  /// answer as not known to be saved, and handed to [onFailure].
  Future<bool> _guarded(
    String what,
    Future<void> Function() action, {
    void Function(Object error)? onFailure,
    String? Function(AppLocalizations l10n, Object error)? words,
  }) async {
    final l10n = context.l10n;
    RefusalAction? wayOut;
    final problem = await guardSave(
      domain: 'projects',
      message: 'project $what failed',
      action: action,
      problem: (e) {
        onFailure?.call(e);
        if (!writeMayBeSaved(e)) wayOut = refusalLinkOf(l10n, e);
        if (projectDraftGone(e)) return l10n.projectsDraftUnavailable;
        return words?.call(l10n, e) ?? projectFailureText(l10n, e);
      },
    );
    if (problem != null && mounted) AppSnack.error(context, problem, wayOut: wayOut);
    return problem == null;
  }

  /// Files the bill of the purchase [entry] and reads the project and the purchases again, also when somebody closed it.
  Future<void> _bill(String w, ProjectEntry entry) => _busyWith(w, () async {
    final repo = ref.read(projectActionsProvider);
    var closed = false;
    final done = await _guarded('bill', () => repo.bill(w, entry), onFailure: (e) => closed = projectClosed(e));
    if (!(done || closed) || !mounted) return;
    await savedTo(ref, [if (closed) 'freelance_projects', 'project_entries', 'purchase_documents']);
  });

  /// Runs [act] on an entry and reads the project and its figures again, also when somebody else was faster.
  Future<void> _onEvent(String w, String what, Future<void> Function(ProjectActions acts) act) => _busyWith(w, () async {
    var overtaken = false;
    final done = await _guarded(
      what,
      () => act(ref.read(projectActionsProvider)),
      words: projectEventFailureText,
      onFailure: (e) => overtaken = projectEventOvertaken(e),
    );
    if ((done || overtaken) && mounted) await savedTo(ref, const ['project_entries']);
  });

  Future<void> _remove(String w, ProjectEntry entry) async {
    final booking = entry.booking, open = projectBookingOpener(ref, booking);
    if (!await confirmEntryRemoval(context, booking: booking, open: open) || !mounted) return;
    await _busyWith(w, () async {
      final repo = ref.read(projectActionsProvider);
      if (!await _guarded('remove', () => repo.remove(w, entry))) return;
      if (mounted) await savedTo(ref, const ['project_entries']);
    });
  }

  /// Opens the sales draft of [entry]: the issued invoice once there is one, else the invoice editor over the draft.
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
    if (opening.issued case final issued?) return _visit(w, Routes.invoice(issued));
    await projectDraftPage.open<void>(context, opening.draft);
    await _backFromInvoice(w);
  });

  /// Opens the document at [address] and reads the project again on the way back. On a large window it opens beside its own
  /// list, and this page is left.
  Future<void> _visit(String w, String address) async {
    if (recordBesideList(context)) return openRecordFrom(context, address);
    await visitRecordOver(context, address);
    await _backFromInvoice(w);
  }

  /// Opens a new purchase order, to [supplier] and for the project [id] when they are named, and reads the project again on
  /// the way back.
  Future<void> _order(String w, String? id, {String? supplier}) async {
    if (_busy) return;
    await PurchaseOrderSheet(context, ref).open(workspaceId: w, supplierId: supplier, projectId: id);
    if (mounted && _space == w) await savedTo(ref, const ['project_entries', 'purchase_orders']);
  }

  /// Reads the project of workspace [w] again when the person comes back from an invoice opened here: it may be issued,
  /// paid or gone by now, by somebody else too.
  Future<void> _backFromInvoice(String w) async {
    if (mounted && _space == w) await savedTo(ref, const ['project_entries']);
  }

  /// Opens the choice of the work of [project] of [book] that goes on an invoice, and then what the person went on to:
  /// the new draft in the invoice editor, a draft that stood before, or an order that is invoiced already.
  Future<void> _choose(String w, ProjectBook book, Project project, ProjectContacts contacts) async {
    if (_busy || _space != w) return;
    final next = await openProjectInvoice(
      context,
      workspaceId: w,
      book: book,
      project: project,
      contacts: contacts,
      request: _invoiceAsked,
    );
    if (!mounted || _space != w) return;
    switch (next) {
      case ProjectInvoiceMade(:final draft):
        await projectDraftPage.open<void>(context, draft);
        await _backFromInvoice(w);
      case ProjectInvoiceStanding(:final entry):
        await _openDraft(w, entry);
      case ProjectInvoiceOrder(:final id):
        openRecordFrom(context, Routes.moneyOrder(id));
      case null:
        // the draft may be there although no answer came
        if (_invoiceAsked.open) await _backFromInvoice(w);
    }
  }

  /// #5012 (S3) -- on a server that does not say how far the work is: puts all open time and sales of [project] into one
  /// sales draft and opens it in the invoice editor; a refusal is said and nothing opens.
  Future<void> _invoice(String w, Project project) => _busyWith(w, () async {
    final repo = ref.read(projectActionsProvider);
    ProjectDraftOpening? draft;
    final id = _invoiceAsked.idFor(project.id, const {}, bills: true, newId: newRequestId);
    final done = await _guarded(
      'invoice',
      () async => draft = await repo.invoice(w, project.id, requestId: id),
      onFailure: (e) {
        if (!writeMayBeSaved(e)) _invoiceAsked.answered();
      },
    );
    if (!done) return;
    _invoiceAsked.answered();
    final opening = draft;
    if (opening == null || !mounted) return;
    unawaited(savedTo(ref, const ['project_entries', 'purchase_documents']));
    if (_space != w) return;
    await projectDraftPage.open<void>(context, opening.draft);
    await _backFromInvoice(w);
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
    if (_busy || _space != w || !ref.read(openProjectBookProvider((workspaceId: w, project: widget.projectId))).isCurrent) return;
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
    _followAddress();
    final l10n = context.l10n;
    final w = ref.watch(currentWorkspaceProvider).value?.id;
    final read = w == null ? null : ref.watch(openProjectBookProvider((workspaceId: w, project: widget.projectId)));
    // #4414 kept: the bar names what was read; the failure is drawn by AsyncReadBody
    final project = read == null || read.hasError ? null : read.value?.project(widget.projectId);
    final title = project?.title ?? l10n.projectsKindProject;
    final tabs = AppTabBar.bottom(
      context,
      controller: _tabs,
      barKey: const ValueKey('project-tabs'),
      tabs: [
        for (final tab in ProjectTab.values)
          AppTab(switch (tab) {
            ProjectTab.overview => l10n.stockItemSectionOverview,
            ProjectTab.work => l10n.projectsTabWork,
            ProjectTab.team => l10n.projectsTabTeam,
          }),
      ],
    );
    final bar = switch (widget.onClose) {
      // beside the projects table: the project's own header and its close
      final close? => titledRecordPaneBar(context, title: BarTitle(title), onClose: close, bottom: tabs),
      null => pageBar(context, title: title, bottom: tabs),
    };
    // the bar and then the part, stated: by its place on the screen a part scrolled up would come before the bar
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(secondary: PageTraversalPolicy()),
      child: Scaffold(
        appBar: PreferredSize(
          preferredSize: bar.preferredSize,
          child: FocusTraversalOrder(order: const NumericFocusOrder(1), child: bar),
        ),
        body: FocusTraversalOrder(
          order: const NumericFocusOrder(2),
          child: w == null || read == null
              ? const SizedBox.shrink()
              : TabBarView(
                  controller: _tabs,
                  children: [for (final tab in ProjectTab.values) _part(w, read, tab)],
                ),
        ),
      ),
    );
  }

  /// The part [tab] of the page in workspace [w]: what the book [read] answers, or that it could not be read. The
  /// figures of the overview stand also without the book.
  Widget _part(String w, AsyncValue<ProjectBook> read, ProjectTab tab) {
    final l10n = context.l10n;
    final kept = keptUnlessRefused(read, refuses: refusesTheReader);
    final key = (workspaceId: w, project: widget.projectId);
    final figures = tab == ProjectTab.overview ? ref.watch(projectOverviewProvider(key)) : null;
    return ListView(
      key: PageStorageKey('project-part-${tab.name}'),
      padding: AppSpacing.mdAll,
      children: [
        // the line of the read itself shows a book that is read again
        if (_busy && read.isCurrent) const LinearProgressIndicator(),
        AsyncReadBody<ProjectBook>.part(
          value: read,
          onRetry: () => readOpenProjectAgain(ref, key),
          retryKey: const ValueKey('projects-retry'),
          refusal: (error) => classifyReadFailure(error) == ReadFailure.transient ? null : l10n.projectsUnavailable,
          data: (book) => _content(w, book, tab, current: read.isCurrent, figures: figures),
        ),
        // #4414 kept: the shared view above says the failure; the figures stand beside it
        if (figures != null && kept.hasError && !kept.hasValue) ...[
          const SizedBox(height: AppSpacing.md),
          _figures(figures),
        ],
      ],
    );
  }

  /// The figures as [read], or that they could not be read, with their own retry.
  Widget _figures(AsyncValue<ProjectOverview> read) => AsyncReadBody<ProjectOverview>.part(
    value: read,
    onRetry: () => ref.invalidate(projectOverviewProvider),
    retryKey: const ValueKey('project-figures-retry'),
    refusal: (error) => projectGone(error) ? context.l10n.projectsGone : null,
    data: (overview) => ProjectFigures(overview: overview),
  );

  /// The part [tab] of the project of [book]. While the book is not [current] (it is read again after a save, or that
  /// read failed) nothing can be changed: an editor would open on the values of before.
  Widget _content(
    String w,
    ProjectBook book,
    ProjectTab tab, {
    required bool current,
    required AsyncValue<ProjectOverview>? figures,
  }) {
    final l10n = context.l10n;
    final project = book.project(widget.projectId);
    if (project == null) return Text(l10n.projectsGone, key: const ValueKey('project-gone'));
    final contacts = watchProjectContacts(ref, w);
    final people = watchProjectPeople(ref, l10n, book, project);
    final shown = ProjectShown(
      project: project,
      entries: book.entriesOf(project.id), waiting: book.waitingOf(project.id),
      contacts: contacts,
      today: projectDay(projectToday(ref.watch(businessCalendarProvider), ref.watch(clockProvider).now())),
      people: people,
    );
    final actions = _actions(w, book, project, contacts, current: current);
    // only what changes the project waits; what is read stays in reach
    Widget waits(Widget child) => AbsorbPointer(absorbing: _busy || !current, child: child);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (contacts.partial || people.failed)
          InlineBanner(
            icon: Icons.person_off_outlined,
            text: l10n.projectsContactsPartial,
            actionLabel: l10n.commonRetry,
            onAction: () => readProjectNamesAgain(ref, w),
            actionKey: const ValueKey('project-names-retry'),
          ),
        ...switch (tab) {
          ProjectTab.overview => [
            waits(
              ProjectHead(
                shown: shown,
                actions: actions,
                // #4414 kept: the shared view of the figures below says the failure
                next: figures == null || figures.hasError ? null : figures.value?.next,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (figures != null) _figures(figures),
            const SizedBox(height: AppSpacing.md),
            ProjectDocumentsPart(workspaceId: w, project: project.id, onOpen: (page) => unawaited(_visit(w, page))),
            ProjectTimelinePart(shown: shown, onAll: actions.openWork),
          ],
          ProjectTab.work => [waits(ProjectWorkPart(shown: shown, actions: actions))],
          ProjectTab.team => [waits(ProjectTeamPart(shown: shown, actions: actions))],
        },
      ],
    );
  }

  /// What can be done with [project] of [book]; the project itself is changed only on [current] values.
  ProjectPageActions _actions(
    String w,
    ProjectBook book,
    Project project,
    ProjectContacts contacts, {
    required bool current,
  }) {
    final scope = ProjectEditorScope(book: book, active: project.id);
    void add(ProjectKind kind, {ProjectEntry? event}) => _edit(w, kind, scope, project, event: event);
    final features = ref.watch(enabledFeaturesSyncProvider);
    final orderFor = mayOrderForProject(ref, project) ? project.id : null;
    return ProjectPageActions(
      add: add,
      invoice: () => book.knowsStates ? _choose(w, book, project, contacts) : _invoice(w, project),
      schedule: features.contains(WorkspaceFeature.projectSchedule)
          ? () => unawaited(context.push(Routes.projectSchedule(project.id)))
          : null,
      edit: current && !_busy ? () => _edit(w, ProjectKind.project, scope, project, change: true) : null,
      openWork: () => _tabs.animateTo(ProjectTab.work.index),
      order: orderFor == null ? null : () => _order(w, orderFor),
      entry: ProjectEntryActions(
        logTime: project.closed ? null : (e) => add(ProjectKind.time, event: e),
        bill: project.closed ? null : (e) => _bill(w, e),
        remove: (e) => _remove(w, e),
        openDraft: (e) => _openDraft(w, e),
        openBill: (e) => openRecordFrom(context, '$purchaseDocPath/${e.bill}'),
        done: (e) => _onEvent(w, 'done', (acts) => acts.done(w, e)),
        reopen: (e) => _onEvent(w, 'reopen', (acts) => acts.reopen(w, e)),
        assign: (e) {
          if (!_busy && current) unawaited(openProjectAssign(context, workspaceId: w, book: book, event: e));
        },
        setBillable: project.closed
            ? null
            : (e, {required billable}) => _onEvent(w, 'billable', (acts) => acts.setBillable(w, e, billable: billable)),
        order: mayOrderFromProject(ref) ? (e) => _order(w, orderFor, supplier: e.supplier) : null,
      ),
    );
  }
}
