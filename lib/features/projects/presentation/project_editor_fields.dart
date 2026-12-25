// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields of the projects editor, by the kind it files: a project has its
// own form (project_form_fields.dart); an event its project and
// start; time and sales the customer's price and, beside it, the supplier's
// cost; everything but a project and an event its supplier.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project.dart';
import '../domain/project_amount.dart';
import '../domain/project_rules.dart';
import 'project_editor_state.dart';
import 'project_form_fields.dart';
import 'project_people_fields.dart';
import 'project_time_words.dart';
import 'project_words.dart';

/// The fields of [editor]; [refresh] redraws them after a choice.
List<Widget> projectEditorFields(
  BuildContext context,
  ProjectEditorState editor,
  VoidCallback refresh,
) {
  final l10n = context.l10n;
  final kind = editor.kind;
  if (kind == ProjectKind.project) {
    return [
      for (final (i, field) in projectFormFields(context, editor, refresh).indexed)
        KeyedSubtree(key: ValueKey((editor.fills, i)), child: field),
    ];
  }
  return [
    projectTextField(editor, ProjectField.label, switch (kind) {
      ProjectKind.time => l10n.projectsFieldWorkType,
      ProjectKind.partner => l10n.projectsFieldRole,
      _ => l10n.projectsFieldName,
    }),
    if (kind == ProjectKind.time) _rates(l10n, appFormatOf(context), editor),
    if (kind == ProjectKind.event) _projectPicker(l10n, editor, refresh),
    if (kind != ProjectKind.partner) _day(context, editor, refresh),
    if (editor.timed) ..._timeFields(context, editor, refresh),
    if (editor.sold) FieldPair(first: _price(l10n, editor), second: _cost(l10n, editor)),
    if (editor.supplied)
      ProjectSupplierField(
        key: const ValueKey('project-field-supplier'),
        editor: editor,
        onChosen: refresh,
      ),
    if (kind == ProjectKind.purchase) _cost(l10n, editor),
  ];
}

/// What the customer pays, before VAT.
Widget _price(AppLocalizations l10n, ProjectEditorState editor) => projectNumberField(
  editor,
  ProjectField.sell,
  editor.kind == ProjectKind.time ? l10n.projectsFieldSellHourly : l10n.projectsFieldSell,
);

/// What the supplier asks, before VAT.
Widget _cost(AppLocalizations l10n, ProjectEditorState editor) => projectNumberField(
  editor,
  ProjectField.cost,
  editor.kind == ProjectKind.time ? l10n.projectsFieldCostHourly : l10n.projectsFieldCost,
  helper: l10n.projectsCostHelper,
);

/// The rates used on the project, one tap filling the work type and price.
Widget _rates(AppLocalizations l10n, AppFormat format, ProjectEditorState editor) => Wrap(
  children: [
    for (final e in projectRates(editor.request.scope.book.entriesOf(editor.project)))
      if (e.sell case final price?)
        ActionChip(
          key: ValueKey('project-rate-${e.id}'),
          label: Text(l10n.projectsRate(e.label, projectMoney(format, price))),
          onPressed: () {
            editor.fields[ProjectField.label].text = e.label;
            editor.fields[ProjectField.sell].text = projectAmountText(price);
          },
        ),
  ],
);

Widget _projectPicker(
  AppLocalizations l10n,
  ProjectEditorState editor,
  VoidCallback refresh,
) => AppDropdownField<String>(
  key: const ValueKey('project-field-project'),
  fieldKey: ProjectField.project,
  label: l10n.projectsKindProject,
  value: editor.project,
  items: [for (final p in editor.request.scope.book.projects) (p.id, p.title)],
  onChanged: (v) {
    editor.project = v;
    refresh();
  },
);

/// The day of an entry.
Widget _day(BuildContext context, ProjectEditorState editor, VoidCallback refresh) =>
    ProjectStartField(key: const ValueKey('project-field-day'), editor: editor, label: context.l10n.sessionHoursExceptionDate, onChanged: refresh);

List<Widget> _timeFields(
  BuildContext context,
  ProjectEditorState editor,
  VoidCallback refresh,
) {
  final l10n = context.l10n;
  return [
    AppTextField(
      key: const ValueKey('project-field-minutes'),
      controller: editor.fields[ProjectField.minutes],
      fieldKey: ProjectField.minutes,
      label: l10n.projectsFieldTime,
      helper: projectTimeReading(l10n, appFormatOf(context), editor.fields.text(ProjectField.minutes)),
      onChanged: (_) => refresh(),
    ),
    Builder(
      builder: (context) => TextButton(
        key: const ValueKey('project-field-at'),
        onPressed: () async {
          final t = await showAppTimePicker(
            context: context,
            initialTime: editor.at ?? const TimeOfDay(hour: 9, minute: 0),
          );
          if (t == null || !context.mounted) return;
          editor.at = t;
          FormErrorsScope.maybeOf(context)?.onEdit('at');
          refresh();
        },
        child: Text(
          editor.at?.format(context) ??
              (editor.kind == ProjectKind.time
                  ? l10n.projectsShowOnCalendar
                  : l10n.projectsChooseStart),
        ),
      ),
    ),
    const _TimeProblem(),
  ];
}

/// The start time's problem, under its button.
class _TimeProblem extends StatelessWidget {
  const _TimeProblem();

  @override
  Widget build(BuildContext context) {
    final problem = FormErrorsScope.maybeOf(context)?.errors[ProjectField.at];
    if (problem == null) return const SizedBox.shrink();
    return Text(
      problem,
      key: const ValueKey('project-time-problem'),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    );
  }
}
