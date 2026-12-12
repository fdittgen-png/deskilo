// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1288 S4 — the owner's list of the questions their space asks.
//
// Everything a question needs is in the editor sheet; this is the list,
// the way in, and the save. A question is never deleted from here: 0248
// lets it be put aside, because deleting one would take the answers with
// it and somebody would find out months later.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../domain/workspace_field.dart';
import '../../providers/workspace_fields_providers.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/question_editor_sheet.dart';

class QuestionsScreen extends ConsumerStatefulWidget {
  const QuestionsScreen({super.key});

  static const Key addKey = Key('questions-add');

  static Key rowKeyFor(String fieldKey) => ValueKey('questions-row-$fieldKey');

  @override
  ConsumerState<QuestionsScreen> createState() => _QuestionsScreenState();
}

class _QuestionsScreenState extends ConsumerState<QuestionsScreen> {
  bool _saving = false;

  Future<void> _edit(WorkspaceField? field) async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final locale = workspace.defaultLocale.isEmpty
        ? 'en'
        : workspace.defaultLocale;
    // #4795 -- still a sheet: its editor's switches and choices move to the form kit before it opens as a task
    // (slice 7 of #4795, the sheets without fields)
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => QuestionEditorSheet(
        initial: field,
        workspaceName: workspace.name,
        workspaceLocale: locale,
        saving: _saving,
        onSave: (draft) async {
          Navigator.of(sheetContext).pop();
          await _save(workspace.id, draft);
        },
      ),
    );
  }

  Future<void> _save(String workspaceId, WorkspaceField draft) async {
    final l10n = context.l10n;
    setState(() => _saving = true);
    final repository = ref.read(workspaceFieldsRepositoryProvider);
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'workspace question update failed',
      // Its own sentence: the server refuses a type change under
      // existing answers and a choice somebody has already made, and an
      // owner needs to know THAT rather than that something went wrong.
      //
      // It is also TRUE, which it was not until 0252. This used to be
      // two calls, and when the choices were refused the question had
      // already landed — live for members, a choice question with no
      // choices — under a message saying it had not been saved (#1532).
      errorText: l10n.questionEditorSaveFailed,
      action: () => repository.saveField(
        workspaceId,
        draft,
        options: draft.type.isChoice ? draft.options : null,
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    ref.invalidate(workspaceFieldsProvider);
    AppSnack.success(context, l10n.billingSaved);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final fields = ref.watch(workspaceFieldsProvider);
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final locale = (workspace?.defaultLocale.isEmpty ?? true) ? 'en' : workspace!.defaultLocale;
    String state(WorkspaceField f) => f.active ? '' : l10n.questionsInactive;
    // #4795 slice 3 -- a Records page: the questions in a table, the worded "Add a question" in the bar
    return MasterListPage(
      title: l10n.questionsTitle,
      intro: l10n.questionsSubtitle,
      create: ListNew(key: QuestionsScreen.addKey, label: l10n.questionsAdd, onPressed: _saving ? null : () => _edit(null)),
      table: RecordsTable<WorkspaceField>(
        tableId: 'questions',
        rows: fields.recordRows,
        state: fields.recordsState,
        error: fields.error,
        onRetry: () => ref.invalidate(workspaceFieldsProvider),
        keyOf: (f) => f.key,
        searchText: (f) => '${f.labelIn(locale)} ${questionTypeLabel(l10n, f.type)}',
        onOpen: (f) {
          if (!_saving) unawaited(_edit(f));
        },
        empty: Center(child: Text(l10n.questionsEmpty)),
        columns: [
          RecordColumn(
            id: 'question',
            label: l10n.questionsColumn,
            flex: 4,
            hideable: false,
            sortKey: (f) => f.labelIn(locale).toLowerCase(),
            cell: (_, f) => Text(f.labelIn(locale), key: QuestionsScreen.rowKeyFor(f.key), overflow: TextOverflow.ellipsis),
          ),
          RecordColumn(
            id: 'type',
            label: l10n.questionEditorType,
            flex: 2,
            sortKey: (f) => questionTypeLabel(l10n, f.type),
            cell: (_, f) => Text(questionTypeLabel(l10n, f.type)),
          ),
          RecordColumn(id: 'state', label: l10n.masterListState, staysBeside: false, cell: (_, f) => Text(state(f))),
        ],
        cardBuilder: (context, f) => RecordCard<WorkspaceField>(
          key: QuestionsScreen.rowKeyFor(f.key),
          row: f,
          title: f.labelIn(locale),
          subtitle: [questionTypeLabel(l10n, f.type), if (!f.active) l10n.questionsInactive].join(' · '),
        ),
      ),
    );
  }
}
