// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The task that chooses which time and sales of a project go on its next invoice. Nothing is written before "Create
// draft". When somebody else was faster nothing is lost: the task reads the project again, shows how every line stands
// now and keeps the other ticks. When no answer came the choice stays as it was sent, so the next press asks for the
// same draft and none is made twice.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../core/ui/read_failure_words.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../domain/project_dates.dart' show projectDay;
import '../domain/project_invoice_choice.dart';
import '../domain/project_rules.dart';
import '../providers/project_milestone_providers.dart';
import '../providers/project_providers.dart';
import 'project_contacts.dart';
import 'project_entry_line.dart';
import 'project_invoice_lines.dart';
import 'project_people_shown.dart';
import 'project_price_form.dart';
import 'project_words.dart';

/// Where the person goes on to from the choice; the page opens it once the task is closed.
sealed class ProjectInvoiceNext {
  const ProjectInvoiceNext();
}

/// To the invoice editor, over the new [draft].
class ProjectInvoiceMade extends ProjectInvoiceNext {
  const ProjectInvoiceMade(this.draft);

  final ProjectRow draft;
}

/// To the draft [entry] stands on already.
class ProjectInvoiceStanding extends ProjectInvoiceNext {
  const ProjectInvoiceStanding(this.entry);

  final ProjectEntry entry;
}

/// To the order [id] of the project, which is invoiced already.
class ProjectInvoiceOrder extends ProjectInvoiceNext {
  const ProjectInvoiceOrder(this.id);

  final String id;
}

/// Opens the choice of the work of [project] in the workspace [workspaceId], as [book] knows it, with the names of
/// [contacts]. Answers where the person goes on to, null when the task was only closed; [request] remembers a request
/// that got no answer.
Future<ProjectInvoiceNext?> openProjectInvoice(
  BuildContext context, {
  required String workspaceId,
  required ProjectBook book,
  required Project project,
  required ProjectContacts contacts,
  required ProjectInvoiceRequest request,
}) async {
  ProjectInvoiceNext? next;
  await showTask<bool>(
    context,
    size: TaskSize.question,
    builder: (_) => _InvoiceForm(
      workspaceId: workspaceId,
      book: book,
      project: project.id,
      contacts: contacts,
      request: request,
      onNext: (to) => next = to,
    ),
  );
  return next;
}

/// The form over the work of one project.
class _InvoiceForm extends ConsumerStatefulWidget {
  const _InvoiceForm({
    required this.workspaceId,
    required this.book,
    required this.project,
    required this.contacts,
    required this.request,
    required this.onNext,
  });

  final String workspaceId, project;

  /// The projects as the page showed them when the task was opened.
  final ProjectBook book;

  /// The names of the suppliers, as the page shows them.
  final ProjectContacts contacts;
  final ProjectInvoiceRequest request;
  final ValueChanged<ProjectInvoiceNext> onNext;

  @override
  ConsumerState<_InvoiceForm> createState() => _InvoiceFormState();
}

class _InvoiceFormState extends ConsumerState<_InvoiceForm> {
  late ProjectBook _book = widget.book;
  late ProjectInvoiceChoice _choice = ProjectInvoiceChoice.of(
    _book.entriesOf(widget.project),
    today: _today,
    milestone: widget.request.milestone,
    only: widget.request.only,
  );

  /// The titles of the project's milestones by their id, in their order.
  Map<String, String> _milestones = const {};

  /// Whether the bills of the suppliers are made with the draft.
  bool _bills = true;

  /// A write is on its way.
  bool _busy = false;

  /// The project was closed or taken away meanwhile: there is nothing to create.
  bool _over = false;

  /// How many ticked entries were no longer ready when the project was read again; 0 when none.
  int _lost = 0;

  /// What is wrong with the last tick or with the last word on whether an entry is billable.
  String? _problem;

  /// The entry of which was just said that it is billable: it is ticked as soon as it is ready.
  String? _wanted;

  /// The day in the business.
  String get _today => projectDay(projectToday(ref.read(businessCalendarProvider), ref.read(clockProvider).now()));

  /// The choice on the screen is the one that was sent and got no answer.
  bool get _unanswered => widget.request.asks(widget.project, _choice.ticked, bills: _bills);

  /// Puts the choice on [book], the project as it stands now; what is no longer ready loses its tick.
  void _adopt(ProjectBook book) {
    final before = _choice.ticked.length;
    _book = book;
    _choice = _choice.onto(book.entriesOf(widget.project), today: _today);
    _lost = before == _choice.ticked.length ? _lost : before - _choice.ticked.length;
    final wanted = _wanted;
    if (wanted != null && _choice.now.any((e) => e.id == wanted)) {
      _wanted = null;
      _choice = _choice.toggled(wanted) ?? _choice;
    }
  }

  /// Shows what a press changed: what is given is new, the rest stays, and the [problem] of the press before goes.
  void _show({ProjectInvoiceChoice? choice, bool? bills, bool? busy, bool? over, String? problem}) => setState(() {
    if (choice != null) _lost = 0;
    _choice = choice ?? _choice;
    _bills = bills ?? _bills;
    _busy = busy ?? _busy;
    _over = over ?? _over;
    _problem = problem;
  });

  /// Shows [choice]; null says that the invoice has no room for one line more.
  void _tick(ProjectInvoiceChoice? choice) => _show(
    choice: choice,
    problem: choice == null ? context.l10n.projectsChoiceFull(ProjectInvoiceChoice.most) : null,
  );

  /// Closes the task and goes on to [next].
  void _leaveFor(ProjectInvoiceNext next) {
    widget.onNext(next);
    Navigator.pop(context);
  }

  /// Says that [entry] is billable, and ticks it once the project was read again. Time without a price is asked for it first.
  Future<void> _makeBillable(ProjectEntry entry) async {
    if (_busy) return;
    final l10n = context.l10n;
    _wanted = entry.id;
    if (entry.unpriced) {
      if (!await openProjectPrice(context, widget.workspaceId, entry)) _wanted = null;
      return;
    }
    _show(busy: true);
    final problem = await guardSave(
      domain: 'projects',
      message: 'project billable failed',
      saves: SavedTables(ref, const ['project_entries']),
      action: () => ref.read(projectActionsProvider).setBillable(widget.workspaceId, entry, billable: true),
      problem: (e) => projectClosed(e) ? l10n.projectsClosedNow : projectFailureText(l10n, e),
    );
    if (!mounted) return;
    if (problem != null) _wanted = null;
    _show(busy: false, problem: problem);
  }

  /// Asks for the draft of what is ticked. Null once it is there, else what to say in the form.
  Future<String?> _create() async {
    final l10n = context.l10n;
    final request = widget.request;
    if (ref.read(currentWorkspaceProvider).value?.id != widget.workspaceId) return l10n.projectsChangeRefused;
    final acts = ref.read(projectActionsProvider);
    final id = request.idFor(widget.project, _choice.ticked, bills: _bills, newId: newRequestId);
    final entries = [for (final e in _choice.chosen) e.id];
    Object? refusal;
    ProjectRow? draft;
    _busy = true;
    final problem = await guardSave(
      domain: 'projects',
      message: 'project invoice failed',
      saves: SavedTables(ref, const ['project_entries', 'purchase_documents']),
      action: () async {
        final made = await acts.invoice(widget.workspaceId, widget.project, requestId: id, entries: entries, bills: _bills);
        draft = made.draft;
        request.answered();
      },
      problem: (e) {
        refusal = e;
        return projectDraftGone(e) ? l10n.projectsDraftUnavailable : projectFailureText(l10n, e);
      },
    );
    _busy = false;
    if (draft case final made?) {
      widget.onNext(ProjectInvoiceMade(made));
      return null;
    }
    final refused = refusal;
    if (refused == null || writeMayBeSaved(refused)) return problem;
    request.answered();
    return mounted ? _refused(l10n, refused, problem) : problem;
  }

  /// What to say of the refusal [error], after the task was put on how the project stands now; [otherwise] when it is
  /// none the choice has words for.
  Future<String?> _refused(AppLocalizations l10n, Object error, String? otherwise) async {
    if (projectRateDays(error) case [..., final day]) return l10n.projectsChoiceRates(appFormatOf(context).isoDay(day));
    final closed = projectClosed(error);
    if (closed || projectGone(error)) {
      _show(over: true);
      await savedTo(ref, const ['freelance_projects', 'project_entries']);
      return closed ? l10n.projectsClosedNow : l10n.projectsGone;
    }
    final notReady = projectEntriesNotReady(error);
    if (notReady.isEmpty) return otherwise;
    _show(choice: _choice.without(notReady.map((e) => e.id)));
    await savedTo(ref, const ['project_entries']);
    return notReady.every((e) => e.why == ProjectNotReady.inReview || e.why == ProjectNotReady.invoiced)
        ? l10n.projectsChoiceOnDraft(notReady.length)
        : l10n.projectsChoiceNotReady(notReady.length);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final key = (workspaceId: widget.workspaceId, project: widget.project);
    final read = ref.watch(openProjectBookProvider(key));
    final titles = ref.watch(projectMilestonesProvider(key));
    final milestones = titles.settled ?? const []; // empty-ok: without the names the work stands in one group
    _milestones = {for (final m in milestones) m.id: m.title};
    // a choice that was sent and got no answer stays as it was, so that it can be sent again as the same request
    if (read.value case final book? when read.isCurrent && !identical(book, _book) && !_busy && !_unanswered) {
      _adopt(book);
    }
    final project = _book.project(widget.project);
    final contacts = widget.contacts;
    final digits = Currencies.minorDigits(format.currencyCode);
    final buys = ref.watch(myPermissionsProvider).contains(WorkspacePermission.managePurchases);
    final closed = project == null || project.closed;
    String bill(ProjectChoiceBill b) {
      final supplier = contacts.suppliers[b.supplier] ?? l10n.purchasesSupplier, amount = projectMoney(format, b.total);
      return b.withVat == 0
          ? l10n.projectsChoiceBill(supplier, amount)
          : l10n.projectsChoiceBillWithVat(supplier, amount, b.withVat);
    }

    return AppFormSheet(
      title: l10n.projectsInvoice,
      submitLabel: _over || closed ? null : l10n.projectsCreateDraft,
      submitKey: const ValueKey('project-choice-create'),
      submitWaits: _busy || !read.isCurrent && !_unanswered,
      validate: () {
        if (_choice.ticked.isNotEmpty) return const {};
        _show(problem: l10n.projectsChoiceNothing);
        return {'entries': l10n.projectsChoiceNothing};
      },
      onSubmit: _create,
      pinned: (context) => ProjectChoiceFoot(
        problem: _problem,
        total: switch (_choice.total(digits)) {
          final total? => projectMoney(format, total),
          null => l10n.stockPutAwayCostUnknown,
        },
        serviceDay: _choice.serviceDay,
        servedLater: _choice.servedLater,
        bills: [if (buys) for (final b in _choice.bills(digits)) bill(b)],
        withBills: _bills,
        onBills: (on) => _show(bills: on),
      ),
      builder: (context, refresh) => [
        // #4414 kept: the lines read before stay, with what the failed read says above them
        if (read.error case final error? when !read.isLoading)
          InlineBanner(
            icon: Icons.cloud_off_outlined,
            text: readFailureWords(l10n, error).text,
            actionLabel: l10n.commonRetry,
            onAction: () => unawaited(savedTo(ref, const ['project_entries'])),
            actionKey: const ValueKey('project-choice-retry'),
          ),
        if (closed && !_over)
          InlineBanner(icon: Icons.lock_outline, text: project == null ? l10n.projectsGone : l10n.projectsClosedNow),
        if (_lost > 0) InlineBanner(icon: Icons.sync_problem_outlined, text: l10n.projectsChoiceNotReady(_lost)),
        ProjectOrderNotice(
          workspaceId: widget.workspaceId,
          project: widget.project,
          onOpen: (id) => _leaveFor(ProjectInvoiceOrder(id)),
        ),
        _lines(l10n, contacts, project, billable: !_busy && !closed && !_over),
      ],
    );
  }

  /// The work of [project]: what is ready up to today, what is ready with a later day, and what is not offered.
  Widget _lines(AppLocalizations l10n, ProjectContacts contacts, Project? project, {required bool billable}) {
    final format = appFormatOf(context);
    final calendar = ref.watch(businessCalendarProvider);
    final digits = Currencies.minorDigits(format.currencyCode);
    final people = project == null ? const ProjectPeopleShown() : watchProjectPeople(ref, l10n, _book, project);
    final choice = _choice;
    final groups = choice.nowBy(_milestones.keys);
    String line(ProjectEntry e) =>
        projectEntryLine(l10n, format, calendar, e, contacts.suppliers[e.supplier], who: people.whoDoes(l10n, e));
    Widget offered(ProjectEntry e) => ProjectChoiceLine(
      entry: e,
      line: line(e),
      // under a sum before VAT; the line itself says the price as it was typed
      amount: switch (projectEntrySales(e, digits)) {
        final net? => projectMoney(format, net),
        null => '',
      },
      ticked: choice.ticked.contains(e.id),
      onTick: () => _tick(_choice.toggled(e.id)),
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.xs),
      child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleSmall)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (choice.offered.isNotEmpty)
          AppCheckbox(
            key: const ValueKey('project-choice-all'),
            value: choice.all,
            title: l10n.projectsChoiceAll,
            onChanged: (on) => _tick(_choice.withAll(ticked: on)),
          ),
        for (final (:milestone, :work) in groups) ...[
          if (groups.length > 1 || milestone != null) heading(_milestones[milestone] ?? l10n.projectMilestoneNone),
          for (final e in work) offered(e),
        ],
        if (choice.later.isNotEmpty) heading(l10n.projectsSalesPlanned),
        for (final e in choice.later) offered(e),
        if (choice.withheld.isNotEmpty || choice.invoiced > 0) heading(l10n.projectsChoiceRest),
        for (final e in choice.withheld)
          ProjectHeldLine(
            entry: e,
            line: line(e),
            onOpenDraft: () => _leaveFor(ProjectInvoiceStanding(e)),
            onBillable: billable ? () => _makeBillable(e) : null,
          ),
        if (choice.invoiced > 0)
          Text(l10n.projectsChoiceInvoiced(choice.invoiced), key: const ValueKey('project-choice-invoiced')),
      ],
    );
  }
}
