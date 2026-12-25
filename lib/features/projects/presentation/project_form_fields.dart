// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of a project: its title and customer, when it runs, the hours and the budget planned for it. Two fields share
// a line where the form has room for both; on a phone each has its own.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../money/presentation/widgets/service_category_picker.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import 'project_editor_state.dart';
import 'project_people_fields.dart';
import 'project_words.dart';

/// The fields of the project [editor] files, in the order one thinks of them; [refresh] redraws them after a choice.
List<Widget> projectFormFields(BuildContext context, ProjectEditorState editor, VoidCallback refresh) {
  final l10n = context.l10n;
  return [
    projectTextField(editor, ProjectField.label, l10n.projectsFieldName),
    FieldPair(
      first: ProjectCustomerField(
        key: const ValueKey('project-field-customer'),
        editor: editor,
        onChosen: refresh,
      ),
      second: ProjectStartField(key: const ValueKey('project-field-day'), editor: editor, label: l10n.projectsFieldStart, onChanged: refresh),
    ),
    FieldPair(
      // the length holds two controls, so it takes the larger part
      firstFlex: 4,
      secondFlex: 5,
      first: _EndField(key: const ValueKey('project-field-end'), editor: editor, onChanged: refresh),
      second: _DurationField(key: const ValueKey('project-duration'), editor: editor, onChanged: refresh),
    ),
    FieldPair(
      first: projectNumberField(editor, ProjectField.hours, l10n.projectsFieldHours),
      second: projectNumberField(editor, ProjectField.budget, l10n.projectsFieldBudget),
    ),
    _More(editor: editor, onChosen: refresh),
  ];
}

/// The text field [key] of [editor].
Widget projectTextField(ProjectEditorState editor, String key, String label) =>
    AppTextField(
      key: ValueKey('project-field-$key'),
      controller: editor.fields[key],
      fieldKey: key,
      label: label,
    );

/// A number field: digits and a decimal separator only.
Widget projectNumberField(ProjectEditorState editor, String key, String label, {String? helper, VoidCallback? onChanged}) =>
    AppTextField(
      key: ValueKey('project-field-$key'),
      controller: editor.fields[key],
      fieldKey: key,
      label: label,
      helper: helper,
      onChanged: onChanged == null ? null : (_) => onChanged(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
    );

/// The day an entry was done or a project starts. A project's end stays when it moves.
class ProjectStartField extends StatelessWidget {
  const ProjectStartField({super.key, required this.editor, required this.label, required this.onChanged});

  final ProjectEditorState editor;
  final String label;

  /// Told after the day is kept, to draw the form again.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => AppDateField(
    fieldKey: ProjectField.start,
    label: label,
    value: editor.day,
    first: DateTime(1900),
    last: DateTime(2200),
    isRequired: true,
    onChanged: (read) {
      editor
        ..startProblem = read.problem
        ..startMissing = read.date == null
        ..changeStart(read.date ?? editor.day);
      onChanged();
    },
  );
}

/// A project's last day, which says at once when it lies before the first.
class _EndField extends StatelessWidget {
  const _EndField({super.key, required this.editor, required this.onChanged});

  final ProjectEditorState editor;

  /// Told after the day is kept, to draw the form again.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => AppDateField(
    fieldKey: ProjectField.end,
    label: context.l10n.projectsFieldEnd,
    value: editor.end,
    error: editor.endsBeforeStart ? context.l10n.projectsEndBeforeStart : null,
    first: DateTime(1900),
    last: DateTime(2200),
    onChanged: (read) {
      editor
        ..endProblem = read.problem
        ..changeEnd(read.date);
      onChanged();
    },
  );
}

/// How long a project lasts: a number and its unit, on one line. It works out the end, and the end works out it.
class _DurationField extends StatelessWidget {
  const _DurationField({super.key, required this.editor, required this.onChanged});

  final ProjectEditorState editor;

  /// Told after the length is taken over, to draw the form again.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: projectNumberField(
            editor,
            ProjectField.duration,
            l10n.projectsFieldDuration,
            // recorder-key-exempt: projectNumberField keys the field by its name
            onChanged: () {
              editor.changeDuration();
              onChanged();
            },
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          flex: 3,
          child: AppDropdownField<ProjectDurationUnit>(
            key: const ValueKey('project-field-unit'),
            label: l10n.scheduleUnitLabel,
            value: editor.unit,
            items: [for (final u in ProjectDurationUnit.values) (u, projectUnitName(l10n, u))],
            onChanged: (unit) {
              if (unit != null) editor.changeUnit(unit);
              onChanged();
            },
          ),
        ),
      ],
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
          // a name from before stands in the field until a category is chosen; it is no choice of its own
          noneLabel: editor.unlinked ?? l10n.servicesCategoryNone,
          helper: editor.unlinked == null ? null : l10n.projectsChooseCategory,
          onChanged: (c) {
            if (c == null && editor.unlinked != null) return;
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
