// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields of the projects editor, by the kind it files: a project asks
// its category, customer, budget and length; an event its project and
// start; time and sales the customer's price and, beside it, the supplier's
// cost; everything but a project and an event its supplier.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/presentation/widgets/service_category_picker.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../domain/project_rules.dart';
import 'project_editor_state.dart';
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
    if (editor.sold) FieldPair(first: _price(l10n, editor), second: _cost(l10n, editor)),
    if (editor.supplied)
      ProjectSupplierField(
        key: const ValueKey('project-field-supplier'),
        editor: editor,
        onChosen: refresh,
      ),
    if (kind == ProjectKind.purchase) _cost(l10n, editor),
    if (kind == ProjectKind.project) _More(editor: editor, onChosen: refresh),
  ];
}

Widget _text(ProjectEditorState editor, String key, String label) =>
    AppTextField(
      key: ValueKey('project-field-$key'),
      controller: editor.fields[key],
      fieldKey: key,
      label: label,
    );

/// What the customer pays, before VAT.
Widget _price(AppLocalizations l10n, ProjectEditorState editor) => _number(
  editor,
  ProjectField.sell,
  editor.kind == ProjectKind.time ? l10n.projectsFieldSellHourly : l10n.projectsFieldSell,
);

/// What the supplier asks, before VAT.
Widget _cost(AppLocalizations l10n, ProjectEditorState editor) => _number(
  editor,
  ProjectField.cost,
  editor.kind == ProjectKind.time ? l10n.projectsFieldCostHourly : l10n.projectsFieldCost,
  helper: l10n.projectsCostHelper,
);

/// A number field: digits and a decimal separator only.
Widget _number(ProjectEditorState editor, String key, String label, {String? helper}) =>
    AppTextField(
      key: ValueKey('project-field-$key'),
      controller: editor.fields[key],
      fieldKey: key,
      label: label,
      helper: helper,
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
  ProjectCustomerField(
    key: const ValueKey('project-field-customer'),
    editor: editor,
    onChosen: refresh,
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

/// The day ([last] false) or a project's last day. A start that moves behind the end leaves it as it was, and the end
/// says so at once.
Widget _dayButton(
  BuildContext context,
  ProjectEditorState editor,
  VoidCallback refresh, {
  required bool last,
}) {
  final l10n = context.l10n;
  return AppDateField(
    key: ValueKey(last ? 'project-field-end' : 'project-field-day'),
    fieldKey: last ? ProjectField.end : ProjectField.start,
    label: last ? l10n.projectsFieldEnd : l10n.sessionHoursExceptionDate,
    helper: last ? l10n.projectsEndHelper : null,
    value: last ? editor.end : editor.day,
    error: last && editor.endsBeforeStart ? l10n.projectsEndBeforeStart : null,
    first: DateTime(1900),
    last: DateTime(2200),
    isRequired: !last,
    onChanged: (read) {
      final d = read.date;
      if (last) {
        editor
          ..endProblem = read.problem
          ..end = d;
      } else {
        editor
          ..startProblem = read.problem
          ..startMissing = d == null
          ..day = d ?? editor.day;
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

/// The fields of a project that are rarely needed, folded away: its service category, while the business uses them.
/// Open from the start when the project already has one.
class _More extends ConsumerWidget {
  const _More({required this.editor, required this.onChosen});

  final ProjectEditorState editor;

  /// Told after the choice is kept, to draw the form again.
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.serviceCategories)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    return ExpansionTile(
      key: const ValueKey('project-more'),
      title: Text(l10n.projectsMore),
      initiallyExpanded: editor.category != null || editor.unlinked != null,
      tilePadding: EdgeInsets.zero,
      children: [
        ServiceCategoryPicker(
          key: const ValueKey('project-field-category'),
          fieldKey: ProjectField.category,
          workspaceId: editor.request.workspaceId,
          value: editor.category?.id,
          held: editor.request.project?.categoryId,
          noneLabel: l10n.servicesCategoryNone,
          helper: switch ((editor.category, editor.unlinked)) {
            (null, final text?) => l10n.projectsCategoryNotListed(text),
            _ => null,
          },
          onChanged: (c) {
            editor
              ..category = c == null ? null : (id: c.id, label: c.label)
              ..unlinked = null;
            onChosen();
          },
        ),
      ],
    );
  }
}
