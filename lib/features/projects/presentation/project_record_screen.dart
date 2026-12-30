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

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/cache/read_failure.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/list_detail_route.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/kept_unless_refused.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_tab_bar.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../core/ui/kit/bar_title.dart';
import '../../../core/ui/kit/form_scroll.dart' show PageTraversalPolicy;
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/kit/record_pane_bar.dart';
import '../../money/presentation/screens/purchases_desk.dart' show purchaseDocPath;
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../domain/project_dates.dart' show projectDay;
import '../domain/project_overview.dart';
import '../domain/project_work_filter.dart';
import '../providers/project_name_reads.dart';
import '../providers/project_providers.dart';
import 'project_assign.dart';
import 'project_contacts.dart';
import 'project_documents.dart';
import 'project_editor.dart';
import 'project_figures.dart';
import 'project_milestone_choice.dart';
import 'project_milestones_part.dart';
import 'project_orders.dart';
import 'project_overview_head.dart';
import 'project_parts.dart';
import 'project_people_shown.dart';
import 'project_price_form.dart';
import 'project_record_actions.dart';
import 'project_words.dart';
import 'project_work_list.dart';

/// The project [projectId] of the current workspace.
class ProjectRecordScreen extends ConsumerStatefulWidget {
  const ProjectRecordScreen({super.key, required this.projectId, this.onClose});

  final String projectId;

  /// Set when the project stands beside the projects table: its close.
  final VoidCallback? onClose;

  @override
  ConsumerState<ProjectRecordScreen> createState() => _ProjectRecordScreenState();
}

class _ProjectRecordScreenState extends ConsumerState<ProjectRecordScreen>
    with TickerProviderStateMixin, ProjectRecordActions<ProjectRecordScreen> {
  @override
  String get projectId => widget.projectId;

  /// The open part; it follows the address, and the address follows a tab the person opens.
  late TabController _tabs;

  /// The parts the page has, in the order of their tabs.
  List<ProjectTab> _parts = const [];

  /// The part the address named last; null until it was read.
  ProjectTab? _named;

  /// Whether the project stands beside the projects table.
  bool get _beside => widget.onClose != null;

  /// The part the address names now.
  ProjectTab get _asked {
    final asked = ProjectTab.of(recordQuery(context, ProjectTab.key, beside: _beside));
    return _parts.contains(asked) ? asked : ProjectTab.overview;
  }

  /// The parts of a page whose business has the functions [on].
  static List<ProjectTab> _partsWith(Set<WorkspaceFeature> on) => [
    for (final tab in ProjectTab.values)
      if (tab != ProjectTab.milestones || on.contains(WorkspaceFeature.projectMilestones)) tab,
  ];

  /// Gives the tabs the [parts] when a function was switched meanwhile; the open part stays open where it is still there.
  void _offer(List<ProjectTab> parts) {
    if (listEquals(parts, _parts)) return;
    final before = _tabs, open = parts.indexOf(_parts[_tabs.index]);
    _parts = parts;
    _tabs = TabController(length: parts.length, initialIndex: open < 0 ? 0 : open, vsync: this)..addListener(_nameOpenPart);
    WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_named != null) return;
    _parts = _partsWith(ref.read(enabledFeaturesSyncProvider));
    final asked = _named = _asked;
    _tabs = TabController(length: _parts.length, initialIndex: _parts.indexOf(asked), vsync: this)
      ..addListener(_nameOpenPart);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  /// Writes the part the person opened into the address.
  void _nameOpenPart() {
    final open = _parts[_tabs.index];
    if (open != _asked) setRecordQuery(context, ProjectTab.key, open.word, beside: _beside);
  }

  /// Opens the part the address names once it names another one than before. An address that did not follow a tab yet is
  /// the one of before and moves nothing.
  void _followAddress() {
    final asked = _asked;
    if (asked == _named) return;
    _named = asked;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = _parts.indexOf(asked);
      if (mounted && at >= 0 && _tabs.index != at) _tabs.index = at;
    });
  }

  @override
  Widget build(BuildContext context) {
    _offer(_partsWith(ref.watch(enabledFeaturesSyncProvider)));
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
        for (final tab in _parts)
          AppTab(switch (tab) {
            ProjectTab.overview => l10n.stockItemSectionOverview,
            ProjectTab.work => l10n.projectsTabWork,
            ProjectTab.milestones => l10n.projectMilestonesTab,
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
                  children: [for (final tab in _parts) _part(w, read, tab)],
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
        if (busy && read.isCurrent) const LinearProgressIndicator(),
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
    Widget waits(Widget child) => AbsorbPointer(absorbing: busy || !current, child: child);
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
            ProjectDocumentsPart(workspaceId: w, project: project.id, onOpen: (page) => unawaited(visitDocument(w, page))),
            ProjectTimelinePart(shown: shown, onAll: actions.openWork),
          ],
          ProjectTab.work => [
            waits(
              ProjectWorkPart(
                shown: shown,
                actions: actions,
                list: ProjectWorkList(
                  workspaceId: w,
                  shown: shown,
                  actions: actions,
                  filter: ProjectWorkFilter.read((key) => recordQuery(context, key, beside: _beside)),
                  onFilter: (filter) => setRecordQueries(context, filter.query, beside: _beside),
                ),
              ),
            ),
          ],
          ProjectTab.milestones => [
            waits(
              ProjectMilestonesPart(
                workspaceId: w,
                shown: shown,
                onReview: (m) => unawaited(chooseWork(w, book, project, contacts, milestone: m.id)),
                onOpenLine: (line) => unawaited(openEntryDraft(w, line)),
              ),
            ),
          ],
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
    void add(ProjectKind kind, {ProjectEntry? event}) => openEditor(w, kind, scope, project, event: event);
    final features = ref.watch(enabledFeaturesSyncProvider);
    final orderFor = mayOrderForProject(ref, project) ? project.id : null;
    return ProjectPageActions(
      add: add,
      invoice: () => book.knowsStates ? chooseWork(w, book, project, contacts) : invoiceAll(w, project),
      schedule: features.contains(WorkspaceFeature.projectSchedule)
          ? () => unawaited(context.push(Routes.projectSchedule(project.id)))
          : null,
      edit: current && !busy ? () => openEditor(w, ProjectKind.project, scope, project, change: true) : null,
      openWork: () => _tabs.animateTo(_parts.indexOf(ProjectTab.work)),
      invoiceSelected: project.closed || !book.knowsStates
          ? null
          : (ids) => unawaited(chooseWork(w, book, project, contacts, only: ids)),
      order: orderFor == null ? null : () => orderGoods(w, orderFor),
      entry: ProjectEntryActions(
        logTime: project.closed ? null : (e) => add(ProjectKind.time, event: e),
        bill: project.closed ? null : (e) => billEntry(w, e),
        remove: (e) => removeEntry(w, e),
        openDraft: (e) => openEntryDraft(w, e),
        openBill: (e) => openRecordFrom(context, '$purchaseDocPath/${e.bill}'),
        done: (e) => onEntry(w, 'done', (acts) => acts.done(w, e)),
        reopen: (e) => onEntry(w, 'reopen', (acts) => acts.reopen(w, e)),
        assign: (e) {
          if (!busy && current) unawaited(openProjectAssign(context, workspaceId: w, book: book, event: e));
        },
        setBillable: project.closed
            ? null
            : (e, {required billable}) {
                if (!billable || !e.unpriced) {
                  unawaited(onEntry(w, 'billable', (acts) => acts.setBillable(w, e, billable: billable)));
                } else if (!busy && current) {
                  unawaited(openProjectPrice(context, w, e));
                }
              },
        milestone: project.closed || !_parts.contains(ProjectTab.milestones)
            ? null
            : (e, known) => unawaited(openProjectEntryMilestone(context, w, e, known)),
        order: mayOrderFromProject(ref) ? (e) => orderGoods(w, orderFor, supplier: e.supplier) : null,
      ),
    );
  }
}
