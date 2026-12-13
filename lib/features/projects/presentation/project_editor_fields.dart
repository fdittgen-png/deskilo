// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields of the projects editor, by the kind it files: a project asks
// its category, customer, budget and length; an event its project and
// start; time and sales the customer's price; everything but a project and
// an event its supplier and, once one is chosen, the supplier's price.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/presentation/widgets/service_category_picker.dart';
import '../domain/project.dart';
import '../domain/project_rules.dart';
import 'project_editor.dart';
import 'project_words.dart';


/// The fields of [editor]; [refresh] redraws them after a choice.
List<Widget> projectEditorFields(
  BuildContext context,
  ProjectEditorState editor,
  VoidCallback refresh,
) {
  final l10n = context.l10n;
  final kind = editor.kind;
  return [
    _text(editor, ProjectField.label, switch (kind) {
      ProjectKind.time => l10n.projectsFieldWorkType,
      ProjectKind.partner => l10n.projectsFieldRole,
      _ => l10n.projectsFieldName,
    }),
    if (kind == ProjectKind.time) _rates(l10n, editor),
    if (kind == ProjectKind.project) ..._projectFields(l10n, editor, refresh),
    if (kind == ProjectKind.event) _projectPicker(l10n, editor, refresh),
    if (kind != ProjectKind.partner)
      _dayButton(context, editor, refresh, last: false),
    if (kind == ProjectKind.project)
      _dayButton(context, editor, refresh, last: true),
    if (editor.timed) ..._timeFields(context, editor, refresh),
    if (editor.sold)
      _number(
        editor,
        ProjectField.sell,
        kind == ProjectKind.time
            ? l10n.projectsFieldSellHourly
            : l10n.projectsFieldSell,
      ),
    if (editor.supplied) ..._supplierFields(l10n, editor, refresh),
  ];
}

Widget _text(ProjectEditorState editor, String key, String label) =>
    AppTextField(
      key: ValueKey('project-field-$key'),
      controller: editor.fields[key],
      fieldKey: key,
      label: label,
    );

/// A number field: digits and a decimal separator only.
Widget _number(ProjectEditorState editor, String key, String label) =>
    AppTextField(
      key: ValueKey('project-field-$key'),
      controller: editor.fields[key],
      fieldKey: key,
      label: label,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
    );

/// The rates used on the project, one tap filling the work type and price.
Widget _rates(AppLocalizations l10n, ProjectEditorState editor) => Wrap(
  children: [
    for (final e in projectRates(
      editor.request.scope.book.entriesOf(editor.project),
    ))
      ActionChip(
        key: ValueKey('project-rate-${e.id}'),
        label: Text(l10n.projectsRate(e.label, '${e.sell}')),
        onPressed: () {
          editor.fields[ProjectField.label].text = e.label;
          editor.fields[ProjectField.sell].text = '${e.sell}';
        },
      ),
  ],
);

List<Widget> _projectFields(
  AppLocalizations l10n,
  ProjectEditorState editor,
  VoidCallback refresh,
) => [
  ServiceCategoryPicker(
    key: const ValueKey('project-field-category'),
    fieldKey: ProjectField.category,
    workspaceId: editor.request.workspaceId,
    value: editor.category?.id,
    held: editor.request.project?.categoryId,
    helper: switch ((editor.category, editor.unlinked)) {
      (null, final text?) => l10n.projectsCategoryNotListed(text),
      _ => null,
    },
    onChanged: (c) {
      editor.category = c == null ? null : (id: c.id, label: c.label);
      refresh();
    },
  ),
  AppDropdownField<String>(
    key: const ValueKey('project-field-customer'),
    fieldKey: ProjectField.customer,
    label: l10n.invoicingColCustomer,
    value: editor.customer,
    items: [
      for (final c in editor.request.scope.contacts.customers.entries)
        (c.key, c.value),
    ],
    onChanged: (v) {
      editor.customer = v;
      refresh();
    },
  ),
  _number(
    editor,
    ProjectField.budget,
    l10n.projectsFieldBudget,
  ),
  AppDropdownField<ProjectDurationUnit>(
    key: const ValueKey('project-field-unit'),
    label: l10n.projectsFieldDurationUnit,
    value: editor.unit,
    items: [
      for (final u in ProjectDurationUnit.values) (u, projectUnitName(l10n, u)),
    ],
    onChanged: (v) {
      if (v != null) editor.unit = v;
      refresh();
    },
  ),
  _number(
    editor,
    ProjectField.duration,
    l10n.projectsFieldDuration,
  ),
];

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

/// The day ([last] false) or a project's last day: a later start forgets
/// the last day chosen before it.
Widget _dayButton(
  BuildContext context,
  ProjectEditorState editor,
  VoidCallback refresh, {
  required bool last,
}) {
  final l10n = context.l10n;
  return AppDateField(
    key: ValueKey(last ? 'project-field-end' : 'project-field-day'),
    label: last ? l10n.projectsFieldEnd : l10n.sessionHoursExceptionDate,
    helper: last ? l10n.projectsEndHelper : null,
    value: last ? editor.end : editor.day,
    first: last ? editor.day : DateTime(1900),
    last: DateTime(2200),
    isRequired: !last,
    onChanged: (read) {
      final d = read.date;
      if (last) {
        editor.end = d;
      } else if (d != null && d != editor.day) {
        editor
          ..day = d
          ..end = null;
      } else {
        return;
      }
      refresh();
    },
  );
}

List<Widget> _timeFields(
  BuildContext context,
  ProjectEditorState editor,
  VoidCallback refresh,
) {
  final l10n = context.l10n;
  return [
    _number(
      editor,
      ProjectField.minutes,
      l10n.projectsFieldMinutes,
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

List<Widget> _supplierFields(
  AppLocalizations l10n,
  ProjectEditorState editor,
  VoidCallback refresh,
) {
  final scope = editor.request.scope;
  final entries = scope.book.entriesOf(editor.project);
  final hourly = editor.kind == ProjectKind.time;
  return [
    AppDropdownField<String>(
      key: const ValueKey('project-field-supplier'),
      fieldKey: ProjectField.supplier,
      label: l10n.projectsFieldSupplier,
      value: editor.supplier,
      items: [
        if (editor.sold) ('', l10n.projectsOwnWork),
        for (final s in scope.contacts.suppliers.entries)
          (s.key, [s.value, ...partnerRoles(entries, s.key)].join(' · ')),
      ],
      onChanged: (v) {
        editor.supplier = v == '' ? null : v;
        refresh();
      },
    ),
    if (editor.costed)
      _number(
        editor,
        ProjectField.cost,
        hourly ? l10n.projectsFieldCostHourly : l10n.projectsFieldCost,
      ),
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
