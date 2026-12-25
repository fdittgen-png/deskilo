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
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../providers/project_providers.dart';
import 'project_contacts.dart';
import 'project_editor_fields.dart';
import 'project_editor_state.dart';
import 'project_words.dart';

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
        customers: ref.read(projectCustomerNamesProvider(request.workspaceId)).value?.keys.toSet(),
      ),
      onSubmit: () => _file(ref, editor),
      refusedFields: () => editor.refused,
      builder: (context, refresh) =>
          projectEditorFields(context, editor, refresh),
    );
  });
}

/// Files what [editor] holds. Null once it is filed and the page reads the new book; else what to say in the form.
Future<String?> _file(WidgetRef ref, ProjectEditorState editor) async {
  final l10n = ref.context.l10n;
  final r = editor.request;
  if (ref.read(currentWorkspaceProvider).value?.id != r.workspaceId) {
    return l10n.projectsChangeRefused;
  }
  final repo = ref.read(projectActionsProvider);
  final isNew = r.project == null;
  editor.refused = const {};
  return guardSave(
    domain: 'projects',
    // the change of a project keeps no request open: it may be sent as often as it takes
    message: 'project ${r.kind.wire} save failed',
    requestId: isNew ? r.id : null,
    saves: SavedTables(ref, [if (r.kind == ProjectKind.project) 'freelance_projects' else 'project_entries']),
    problem: (e) {
      editor.refused = editor.refusalAt(l10n, entriesOutsideProject(e) == null ? projectRefusalOf(e) : null);
      if (projectEventGone(e)) unawaited(savedTo(ref, const ['project_entries']));
      return _problem(l10n, e);
    },
    action: () => switch (r.kind) {
      ProjectKind.project => switch (r.project) {
        final opened? => repo.update(r.workspaceId, editor.projectDraft(), opened: opened),
        null => repo.create(r.workspaceId, editor.projectDraft(), editor.filing),
      },
      _ when r.event != null => repo.convert(r.workspaceId, editor.entryDraft()),
      _ => repo.add(r.workspaceId, editor.entryDraft(), editor.filing),
    },
  );
}

/// What the form says above its buttons for [error].
String _problem(AppLocalizations l10n, Object error) => switch (entriesOutsideProject(error)) {
  final n? => l10n.projectsEntriesOutside(n),
  null when entryOnDocument(error) => l10n.projectsEntryOnDocument,
  null when projectEventGone(error) => l10n.projectsEventLogged,
  null => projectFailureText(l10n, error),
};
