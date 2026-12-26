// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The short task that gives an event of a project to somebody: the one field "Who does it" and Save. The change is made
// on who the form shows. When somebody else was faster nothing is overwritten: the form reads the event again, shows who
// stands there now and says so, and the next Save is made on that. An event that was done, logged as time or taken out
// meanwhile is said, and there is nothing to save any more.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/customer_name_text.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/read_failure_words.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../providers/project_providers.dart';
import 'project_editor_state.dart';
import 'project_people_fields.dart';
import 'project_words.dart';
import 'project_worker_choice.dart';

/// Opens the task that says who does [event] of the workspace [workspaceId], as [book] knows it.
Future<void> openProjectAssign(
  BuildContext context, {
  required String workspaceId,
  required ProjectBook book,
  required ProjectEntry event,
}) => showTask<bool>(
  context,
  size: TaskSize.standard,
  builder: (_) => _AssignForm(workspaceId: workspaceId, book: book, event: event),
);

/// The form over one event.
class _AssignForm extends ConsumerStatefulWidget {
  const _AssignForm({required this.workspaceId, required this.book, required this.event});

  final String workspaceId;
  final ProjectBook book;

  /// The event as the page showed it when the form was opened.
  final ProjectEntry event;

  @override
  ConsumerState<_AssignForm> createState() => _AssignFormState();
}

class _AssignFormState extends ConsumerState<_AssignForm> {
  late ProjectEditorState _editor = _on(widget.book, widget.event);

  /// What the server refused of the choice at the last press of Save.
  FieldErrors _refused = const {};

  /// The event was done, logged or taken out meanwhile: there is nothing to save.
  bool _over = false;

  /// The members' names as the form shows them.
  Map<String, String> _names = const {};

  /// The form's state on [event] as [book] knows it: who does it now is chosen.
  ProjectEditorState _on(ProjectBook book, ProjectEntry event) => ProjectEditorState(
    ProjectEditorRequest(
      workspaceId: widget.workspaceId,
      kind: ProjectKind.event,
      day: DateTime.parse(event.day),
      scope: ProjectEditorScope(book: book, active: event.project),
      event: event,
    ),
    null,
    decimals: 0,
  )..doer = (member: event.worker);

  /// Who is chosen now; null after the one chosen turned out to have left.
  ProjectDoer? get _chosen => ProjectWorkerOffer(_editor, ref.read(projectPeopleProvider)).doer;

  @override
  void dispose() {
    _editor.fields.dispose();
    super.dispose();
  }

  /// Gives the event to who is chosen. Null once it is saved, else what to say in the form.
  Future<String?> _save() async {
    final l10n = context.l10n;
    final event = _editor.request.event!;
    if (ref.read(currentWorkspaceProvider).value?.id != widget.workspaceId) return l10n.projectsChangeRefused;
    final member = _chosen?.member;
    final acts = ref.read(projectActionsProvider);
    Object? refusal;
    _refused = const {};
    final problem = await guardSave(
      domain: 'projects',
      message: 'project assign failed',
      saves: SavedTables(ref, const ['project_entries']),
      action: () => acts.assign(widget.workspaceId, event, member),
      problem: (e) {
        refusal = e;
        return projectEventFailureText(l10n, e) ?? projectFailureText(l10n, e);
      },
    );
    final refused = refusal;
    if (problem == null || refused == null || !mounted) return problem;
    if (projectWorkerGone(refused)) {
      _editor.gone = member;
      _refused = {ProjectField.worker: l10n.projectsWorkerGone};
      unawaited(savedTo(ref, const ['members']));
    }
    return projectEventOvertaken(refused) ? _readAgain() : problem;
  }

  /// Reads the event again after somebody was faster, and puts the form on what stands now. What to say of it.
  Future<String?> _readAgain() async {
    final l10n = context.l10n;
    await savedTo(ref, const ['project_entries']);
    if (!mounted) return null;
    final read = ref.read(openProjectBookProvider((workspaceId: widget.workspaceId, project: widget.event.project)));
    final book = read.value;
    // on a book of before the next Save would be refused for the same reason
    if (book == null || !read.isCurrent) {
      final error = read.error;
      return error == null ? l10n.projectsChangeRefused : readFailureWords(l10n, error).text;
    }
    final now = book.entries.where((e) => e.id == widget.event.id).firstOrNull;
    final over = switch (now) {
      null => l10n.projectsEventGone,
      ProjectEntry(kind: != ProjectKind.event) => l10n.projectsEventLogged,
      ProjectEntry(done: true) => l10n.projectsEventDone,
      _ => null,
    };
    if (now == null || over != null) {
      setState(() => _over = true);
      return over;
    }
    _editor.fields.dispose();
    setState(() => _editor = _on(book, now));
    return l10n.projectsWorkerChanged(
      now.worker == null ? l10n.visibilityNobody : customerNameText(l10n, _names[now.worker]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    _names =
        ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
        const {}; // empty-ok: a name that was not read is said to be missing
    return AppFormSheet(
      title: l10n.projectsAssignTitle(widget.event.label),
      submitLabel: _over ? null : l10n.commonSave,
      submitKey: const ValueKey('project-assign-save'),
      validate: () => _chosen == null ? {ProjectField.worker: l10n.projectsChooseMember} : const {},
      onSubmit: _save,
      refusedFields: () => _refused,
      builder: (context, refresh) => [
        if (!_over) ProjectWorkerField(key: const ValueKey('project-field-worker'), editor: _editor, onChosen: refresh),
      ],
    );
  }
}
