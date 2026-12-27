// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The editor of a project (a new one, or the change of one on the same
// form, filled with its values), a new entry on one, or the time a scheduled
// event becomes. Its checks are the domain's (project_rules.dart); the
// server files it, and a refusal keeps the sheet open with what was typed.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/read_failure_words.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../providers/project_providers.dart';
import 'project_contacts.dart';
import 'project_editor_fields.dart';
import 'project_editor_state.dart';
import 'project_milestone_form.dart' show projectMilestoneTables;
import 'project_milestone_words.dart';
import 'project_words.dart';
import 'project_worker_choice.dart';

export 'project_editor_state.dart' show ProjectEditorRequest, ProjectEditorScope;

/// Opens the editor of [request]; true when the server filed it.
Future<bool> openProjectEditor(
  BuildContext context,
  ProjectEditorRequest request,
) {
  final title = request.project == null
      ? projectKindName(context.l10n, request.kind)
      : context.l10n.projectsEditProject;
  final save = context.l10n.commonSave;
  final decimals = Currencies.minorDigits(appFormatOf(context).currencyCode);
  return showScopedFormSheet(context, (ref) {
    final editor = ProjectEditorState(request, ref.read(businessCalendarProvider), decimals: decimals);
    return AppFormSheet(
      title: title,
      submitLabel: save,
      submitKey: const ValueKey('project-editor-save'),
      onDispose: editor.fields.dispose,
      validate: () => editor.problems(
        ref.context.l10n,
        customers: switch (ref.read(projectCustomersProvider(request.workspaceId)).value) {
          final all? => offeredContacts(all, held: editor.held?.customer).keys.toSet(),
          null => null,
        },
        worker: _workerOf(ref, editor),
      ),
      onSubmit: () => _file(ref, editor),
      refusedFields: () => editor.refused,
      remedy: () => editor.alsoChanged.isEmpty
          ? null
          : (
              label: ref.context.l10n.projectsLoadAgain,
              key: const ValueKey('project-load-again'),
              run: () => _loadAgain(ref, editor),
            ),
      builder: (context, refresh) =>
          projectEditorFields(context, editor, refresh),
    );
  });
}

/// What the form of [editor] shows now of who does the entry; null for a kind nobody is asked for.
ProjectWorkerOffer? _workerOf(WidgetRef ref, ProjectEditorState editor) => switch (editor.kind) {
  ProjectKind.time ||
  ProjectKind.event ||
  ProjectKind.partner => ProjectWorkerOffer(editor, ref.read(projectPeopleProvider)),
  _ => null,
};

/// Files what [editor] holds. Null once it is filed and the page reads the new book; else what to say in the form.
Future<String?> _file(WidgetRef ref, ProjectEditorState editor) async {
  final l10n = ref.context.l10n;
  final r = editor.request;
  if (ref.read(currentWorkspaceProvider).value?.id != r.workspaceId) {
    return l10n.projectsChangeRefused;
  }
  final repo = ref.read(projectActionsProvider);
  final isNew = r.project == null;
  final worker = _workerOf(ref, editor);
  editor
    ..refused = const {}
    ..alsoChanged = const {};
  final problem = await guardSave(
    domain: 'projects',
    // the change of a project keeps no request open: it may be sent as often as it takes
    message: 'project ${r.kind.wire} save failed',
    requestId: isNew ? r.id : null,
    saves: SavedTables(ref, [if (r.kind == ProjectKind.project) 'freelance_projects' else 'project_entries']),
    problem: (e) {
      final refusal = entriesOutsideProject(e) == null ? projectRefusalOf(e) : null;
      editor.refused = editor.refusalAt(l10n, refusal, worker: worker);
      if (projectEventChanged(e)) unawaited(savedTo(ref, const ['project_entries']));
      if (refusal?.field == RefusedField.milestone) unawaited(savedTo(ref, projectMilestoneTables));
      if (projectClosed(e)) unawaited(savedTo(ref, const ['freelance_projects']));
      if (projectWorkerGone(e)) {
        editor.gone = worker?.doer?.member;
        unawaited(savedTo(ref, const ['members']));
      }
      return _problem(l10n, e);
    },
    action: () => switch (r.kind) {
      ProjectKind.project => switch (editor.change) {
        final change? => () async {
          editor.alsoChanged = await repo.update(r.workspaceId, editor.projectDraft(), change);
        }(),
        null => repo.create(r.workspaceId, editor.projectDraft(), editor.filing),
      },
      _ when r.event != null => repo.convert(r.workspaceId, editor.entryDraft(worker)),
      _ => repo.add(r.workspaceId, editor.entryDraft(worker), editor.filing),
    },
  );
  if (problem != null || editor.alsoChanged.isEmpty) return problem;
  return l10n.projectsAlsoChanged([for (final part in editor.alsoChanged) projectPartName(l10n, part)].join(', '));
}

/// Fills the form of [editor] with the project as it stands now: what was typed is gone. Null when it did, else why not.
Future<String?> _loadAgain(WidgetRef ref, ProjectEditorState editor) {
  final at = ref.context;
  final l10n = at.l10n;
  final r = editor.request;
  return guardRead<String?>(
    domain: 'projects',
    message: 'the project was not loaded again',
    read: () async {
      final now = (await ref.refresh(projectListProvider(r.workspaceId).future)).project(r.id);
      // the form was left while it was read
      if (!at.mounted) return null;
      if (now == null) {
        editor.alsoChanged = const {};
        return l10n.projectsGone;
      }
      editor.fill(now);
      return null;
    },
    fallback: (error) => readFailureWords(l10n, error).text,
  );
}

/// What the form says above its buttons for [error].
String _problem(AppLocalizations l10n, Object error) => switch (entriesOutsideProject(error)) {
  final n? => l10n.projectsEntriesOutside(n),
  null when entryOnDocument(error) => l10n.projectsEntryOnDocument,
  null when projectEventChanged(error) => l10n.projectsEventLogged,
  null when projectGone(error) => l10n.projectsGone,
  null when projectRefusalOf(error)?.field == RefusedField.milestone => projectMilestoneFailureText(l10n, error),
  null => projectFailureText(l10n, error),
};
