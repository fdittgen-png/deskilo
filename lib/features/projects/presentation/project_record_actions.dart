// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does on the page of a project and what is said when it does not work: the writes on an entry, the way into
// its drafts and documents, the invoice and the editor. The page draws; this keeps the actions.
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/list_detail_route.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/refusal_action.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/app_snack.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/presentation/widgets/purchase_order_sheet.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/project_actions.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../domain/project_draft.dart';
import '../domain/project_invoice_choice.dart';
import '../domain/project_rules.dart';
import '../providers/project_providers.dart';
import 'project_contacts.dart';
import 'project_editor.dart';
import 'project_entry_card.dart' show confirmEntryRemoval, projectBookingOpener;
import 'project_invoice_task.dart';
import 'project_words.dart';
import 'projects_pages.dart';

/// The actions of the page of the project [projectId], one at a time.
mixin ProjectRecordActions<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  /// Whether an action runs now.
  bool busy = false;

  /// The project the page shows.
  String get projectId;

  /// The request for an invoice whose answer did not come yet: the next press for the same work asks for the same draft.
  final _invoiceAsked = ProjectInvoiceRequest();

  /// The workspace shown now.
  String? get shownSpace => ref.read(currentWorkspaceProvider).value?.id;

  /// Runs [action] on workspace [w] once at a time, while [w] is still the
  /// one shown.
  Future<void> busyWith(String w, Future<void> Function() action) async {
    if (busy || shownSpace != w) return;
    setState(() => busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => busy = false);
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
  Future<void> billEntry(String w, ProjectEntry entry) => busyWith(w, () async {
    final repo = ref.read(projectActionsProvider);
    var closed = false;
    final done = await _guarded('bill', () => repo.bill(w, entry), onFailure: (e) => closed = projectClosed(e));
    if (!(done || closed) || !mounted) return;
    await savedTo(ref, [if (closed) 'freelance_projects', 'project_entries', 'purchase_documents']);
  });

  /// Runs [act] on an entry and reads the project and its figures again, also when somebody else was faster.
  Future<void> onEntry(String w, String what, Future<void> Function(ProjectActions acts) act) => busyWith(w, () async {
    var overtaken = false;
    final done = await _guarded(
      what,
      () => act(ref.read(projectActionsProvider)),
      words: projectEventFailureText,
      onFailure: (e) => overtaken = projectEventOvertaken(e),
    );
    if ((done || overtaken) && mounted) await savedTo(ref, const ['project_entries']);
  });

  Future<void> removeEntry(String w, ProjectEntry entry) async {
    final booking = entry.booking, open = projectBookingOpener(ref, booking);
    if (!await confirmEntryRemoval(context, booking: booking, open: open) || !mounted) return;
    await busyWith(w, () async {
      final repo = ref.read(projectActionsProvider);
      if (!await _guarded('remove', () => repo.remove(w, entry))) return;
      if (mounted) await savedTo(ref, const ['project_entries']);
    });
  }

  /// Opens the sales draft of [entry]: the issued invoice once there is one, else the invoice editor over the draft.
  Future<void> openEntryDraft(String w, ProjectEntry entry) => busyWith(w, () async {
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
    if (!done || opening == null || !mounted || shownSpace != w) return;
    if (opening.issued case final issued?) return visitDocument(w, Routes.invoice(issued));
    await projectDraftPage.open<void>(context, opening.draft);
    await _backFromInvoice(w);
  });

  /// Opens the document at [address] and reads the project again on the way back. On a large window it opens beside its own
  /// list, and this page is left.
  Future<void> visitDocument(String w, String address) async {
    if (recordBesideList(context)) return openRecordFrom(context, address);
    await visitRecordOver(context, address);
    await _backFromInvoice(w);
  }

  /// Opens a new purchase order, to [supplier] and for the project [id] when they are named, and reads the project again on
  /// the way back.
  Future<void> orderGoods(String w, String? id, {String? supplier}) async {
    if (busy) return;
    await PurchaseOrderSheet(context, ref).open(workspaceId: w, supplierId: supplier, projectId: id);
    if (mounted && shownSpace == w) await savedTo(ref, const ['project_entries', 'purchase_orders']);
  }

  /// Reads the project of workspace [w] again when the person comes back from an invoice opened here: it may be issued,
  /// paid or gone by now, by somebody else too.
  Future<void> _backFromInvoice(String w) async {
    if (mounted && shownSpace == w) await savedTo(ref, const ['project_entries']);
  }

  /// Opens the choice of the work of [project] of [book] that goes on an invoice, and then what the person went on to:
  /// the new draft in the invoice editor, a draft that stood before, or an order that is invoiced already. With [milestone] the work of that one
  /// is ticked and nothing else, with [only] the entries of these ids.
  Future<void> chooseWork(
    String w,
    ProjectBook book,
    Project project,
    ProjectContacts contacts, {
    String? milestone,
    Set<String>? only,
  }) async {
    if (busy || shownSpace != w) return;
    final next = await openProjectInvoice(
      context,
      workspaceId: w,
      book: book,
      project: project,
      contacts: contacts,
      request: _invoiceAsked
        ..milestone = milestone
        ..only = only,
    );
    if (!mounted || shownSpace != w) return;
    switch (next) {
      case ProjectInvoiceMade(:final draft):
        await projectDraftPage.open<void>(context, draft);
        await _backFromInvoice(w);
      case ProjectInvoiceStanding(:final entry):
        await openEntryDraft(w, entry);
      case ProjectInvoiceOrder(:final id):
        openRecordFrom(context, Routes.moneyOrder(id));
      case null:
        // the draft may be there although no answer came
        if (_invoiceAsked.open) await _backFromInvoice(w);
    }
  }

  /// #5012 (S3) -- on a server that does not say how far the work is: puts all open time and sales of [project] into one
  /// sales draft and opens it in the invoice editor; a refusal is said and nothing opens.
  Future<void> invoiceAll(String w, Project project) => busyWith(w, () async {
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
    if (shownSpace != w) return;
    await projectDraftPage.open<void>(context, opening.draft);
    await _backFromInvoice(w);
  });

  /// Opens the editor of [kind] on [project]; [event] is the scheduled event
  /// that becomes time; [change] changes the project on the form it was
  /// created with.
  Future<void> openEditor(
    String w,
    ProjectKind kind,
    ProjectEditorScope scope,
    Project project, {
    ProjectEntry? event,
    bool change = false,
  }) async {
    if (busy || shownSpace != w || !ref.read(openProjectBookProvider((workspaceId: w, project: projectId))).isCurrent) return;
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
}
