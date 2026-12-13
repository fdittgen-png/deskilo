// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The editor of a new project, a new entry on one, or the time a scheduled
// event becomes. Its checks are the domain's (project_rules.dart); the
// server files it, and a refusal keeps the sheet open with what was typed.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../domain/project_draft.dart';
import '../domain/project_rules.dart';
import '../providers/project_providers.dart';
import 'project_contacts.dart';
import 'project_editor_fields.dart';
import 'project_words.dart';

/// The keys of the editor's fields, under which each one's problem is said.
abstract final class ProjectField {
  static const label = 'label', category = 'category', customer = 'customer';
  static const budget = 'budget', duration = 'duration', project = 'project';
  static const minutes = 'minutes', at = 'at', sell = 'sell';
  static const supplier = 'supplier', cost = 'cost';
}

/// What the editor works on: the book it adds to, the names it offers and
/// the project open on the page (null on the list).
class ProjectEditorScope {
  const ProjectEditorScope({
    required this.book,
    required this.contacts,
    this.active,
  });

  final ProjectBook book;
  final ProjectContacts contacts;
  final String? active;
}

/// One editor of [kind] in [workspaceId] opening on [day]; with [event], the
/// time that scheduled event becomes.
class ProjectEditorRequest {
  ProjectEditorRequest({
    required this.workspaceId,
    required this.kind,
    required this.day,
    required this.scope,
    this.event,
  }) : id = event?.id ?? newRequestId();

  final String workspaceId;
  final ProjectKind kind;
  final DateTime day;
  final ProjectEditorScope scope;
  final ProjectEntry? event;

  /// The id the record is filed under: the event's when converting it.
  final String id;
}

/// Opens the editor of [request]; true when the server filed it.
Future<bool> openProjectEditor(
  BuildContext context,
  ProjectEditorRequest request,
) {
  final title = projectKindName(context.l10n, request.kind);
  final save = context.l10n.commonSave;
  return showScopedFormSheet(context, (ref) {
    final editor = ProjectEditorState(request, ref.read(businessCalendarProvider));
    return AppFormSheet(
      title: title,
      submitLabel: save,
      submitKey: const ValueKey('project-editor-save'),
      onDispose: editor.fields.dispose,
      validate: () => editor.problems(ref.context.l10n),
      onSubmit: () => _file(ref, editor),
      builder: (context, refresh) =>
          projectEditorFields(context, editor, refresh),
    );
  });
}

Future<String?> _file(WidgetRef ref, ProjectEditorState editor) async {
  final l10n = ref.context.l10n;
  final r = editor.request;
  if (ref.read(currentWorkspaceProvider).value?.id != r.workspaceId) {
    return l10n.projectsChangeRefused;
  }
  final repo = ref.read(projectActionsProvider);
  final problem = await guardSave(
    domain: 'projects',
    message: 'project ${r.kind.wire} save failed',
    problem: (_) => l10n.projectsChangeRefused,
    action: () => r.kind == ProjectKind.project
        ? repo.create(r.workspaceId, editor.projectDraft())
        : repo.add(
            r.workspaceId,
            editor.entryDraft(),
            converting: r.event != null,
          ),
  );
  if (problem == null) ref.invalidate(projectBookProvider(r.workspaceId));
  return problem;
}

/// What the editor holds while it is open: the typed fields and the choices.
class ProjectEditorState {
  ProjectEditorState(this.request, this.calendar)
    : day = request.day,
      project = request.scope.active {
    final event = request.event;
    if (event == null) return;
    day = DateTime.parse(event.day);
    final at = event.atTime;
    if (at != null) this.at = TimeOfDay.fromDateTime(projectWall(calendar, at));
    fields[ProjectField.minutes].text = '${event.minutes}';
    fields[ProjectField.label].text = event.label;
  }

  final ProjectEditorRequest request;

  /// The business's calendar, from its context: a start and its wall time are on its clock.
  final WorkspaceCalendar? calendar;
  final fields = FormControllers();
  DateTime day;
  DateTime? end;
  TimeOfDay? at;
  String? project, supplier, customer;

  /// A project's service category, picked: its id and its label.
  ({String id, String label})? category;
  ProjectDurationUnit unit = ProjectDurationUnit.hours;

  ProjectKind get kind => request.kind;

  /// Time and events take minutes and a start time.
  bool get timed => kind == ProjectKind.time || kind == ProjectKind.event;

  /// Time and sales carry the customer's price; their supplier is optional.
  bool get sold => kind == ProjectKind.time || kind == ProjectKind.sale;

  /// Every kind but a project and an event names a supplier.
  bool get supplied => kind != ProjectKind.project && kind != ProjectKind.event;

  /// The supplier's price is asked once one is chosen, except of a partner.
  bool get costed => supplier != null && kind != ProjectKind.partner;

  /// The start the chosen day and time make in the workspace's zone.
  DateTime? get start => switch (at) {
    final t? => projectAt(calendar, day, t.hour, t.minute),
    null => null,
  };

  /// An event needs a start; a start must exist on that day in the zone.
  bool get timeValid {
    final s = start;
    if (s == null) return kind != ProjectKind.event;
    final t = at!;
    return projectWall(calendar, s) ==
        DateTime(day.year, day.month, day.day, t.hour, t.minute);
  }

  /// The problem of every shown field, by its key.
  FieldErrors problems(AppLocalizations l10n) {
    final errors = <String, String>{};
    void check(
      String key, {
      bool optional = false,
      bool whole = false,
      bool money = false,
    }) {
      final problem = projectFieldProblem(
        fields[key].text,
        optional: optional,
        whole: whole,
        money: money,
      );
      if (problem != null) errors[key] = projectProblemText(l10n, problem);
    }

    check(ProjectField.label);
    if (kind == ProjectKind.project) {
      if (category == null) {
        errors[ProjectField.category] = l10n.projectsChooseCategory;
      }
      if (customer == null) {
        errors[ProjectField.customer] = l10n.projectsChooseCustomer;
      }
      check(ProjectField.budget, optional: true, money: true);
      check(ProjectField.duration, optional: true, whole: true);
    }
    if (kind == ProjectKind.event && project == null) {
      errors[ProjectField.project] = l10n.projectsChooseProject;
    }
    if (timed) check(ProjectField.minutes, whole: true);
    if (sold) check(ProjectField.sell, money: true);
    if (supplied && !sold && supplier == null) {
      errors[ProjectField.supplier] = l10n.projectsChooseSupplier;
    }
    if (supplied && costed) check(ProjectField.cost, money: true);
    if (!timeValid) errors[ProjectField.at] = l10n.projectsTimeInvalid;
    return errors;
  }

  String? _amount(String key) {
    final v = fields.text(key);
    return v.isEmpty ? null : projectNumberText(v);
  }

  /// The project the fields describe.
  ProjectDraft projectDraft() {
    final n = int.tryParse(fields.text(ProjectField.duration));
    return ProjectDraft(
      id: request.id,
      title: fields.text(ProjectField.label),
      category: category!.label,
      categoryId: category!.id,
      customer: customer,
      starts: day,
      ends: projectUntil(day, n, unit, end),
      hours: unit == ProjectDurationUnit.hours ? n : null,
      budget: _amount(ProjectField.budget),
    );
  }

  /// The entry the fields describe.
  ProjectEntryDraft entryDraft() => ProjectEntryDraft(
    id: request.id,
    kind: kind,
    project: project,
    label: fields.text(ProjectField.label),
    day: day,
    atTime: start,
    minutes: timed ? int.parse(fields.text(ProjectField.minutes)) : 1,
    supplier: supplier,
    sell: _amount(ProjectField.sell),
    cost: supplier == null ? null : _amount(ProjectField.cost),
  );
}
