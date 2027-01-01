// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields of the projects editor, by the kind it files: a project has its
// own form (project_form_fields.dart); an event its project and
// start; time and sales the customer's price and, beside it, the supplier's
// cost; everything but a project and an event its supplier, and time, an
// event and a place on the team the member who does it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project.dart';
import '../domain/project_amount.dart';
import '../domain/project_rules.dart';
import 'project_also_planned.dart';
import 'project_booking_line.dart';
import 'project_editor_state.dart';
import 'project_form_fields.dart';
import 'project_goods_fields.dart';
import 'project_milestone_choice.dart';
import 'project_people_fields.dart';
import 'project_price_vat.dart';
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
    if (kind == ProjectKind.time && editor.priced) _rates(l10n, appFormatOf(context), editor, refresh),
    if (kind == ProjectKind.event)
      ProjectDoerFields(editor: editor, onChosen: refresh, above: _projectPicker(l10n, editor, refresh)),
    if (kind == ProjectKind.event) projectTextField(editor, ProjectField.place, l10n.projectsFieldPlace),
    if (editor.request.event case final event? when event.booking != null)
      ProjectBookedTimes(key: const ValueKey('project-booked-times'), event: event, booking: event.booking!)
    else ...[
      if (kind != ProjectKind.partner) _day(context, editor, refresh),
      if (editor.timed) ..._timeFields(context, editor, refresh),
    ],
    if (editor.counted) ProjectGoodsFields(key: const ValueKey('project-goods'), editor: editor, onChanged: refresh),
    if (editor.sold) ..._prices(l10n, editor, refresh),
    if (editor.counted) ProjectSaleTotal(editor: editor),
    if (kind == ProjectKind.time || kind == ProjectKind.partner)
      ProjectDoerFields(editor: editor, onChosen: refresh)
    else if (editor.supplied)
      ProjectSupplierField(
        key: const ValueKey('project-field-supplier'),
        editor: editor,
        onChosen: refresh,
      ),
    if (kind == ProjectKind.purchase) _cost(l10n, editor),
    if (editor.timed || editor.sold)
      ProjectMilestoneField(key: const ValueKey('project-milestone'), editor: editor, onChosen: refresh),
  ];
}

/// What time or a sale is sold for and what it costs. Of time it is asked first whether anybody is billed for it: if not, it
/// has no price, and the cost stays.
List<Widget> _prices(AppLocalizations l10n, ProjectEditorState editor, VoidCallback refresh) => [
  if (editor.kind == ProjectKind.time)
    AppSwitchRow(
      key: const ValueKey('project-field-not-billable'),
      title: l10n.projectsNotBillable,
      subtitle: l10n.projectsNotBillableHelp,
      value: editor.notBillable,
      onChanged: (own) {
        editor.notBillable = own;
        refresh();
      },
    ),
  if (editor.priced) ...[
    FieldPair(
      // recorder-key-exempt: projectNumberField keys the field by its name
      first: _price(l10n, editor, onChanged: editor.counted ? refresh : null),
      second: _cost(l10n, editor),
    ),
    ProjectPriceVatSwitch(
      key: const ValueKey('project-price-vat'),
      name: 'project-field-sell',
      known: editor.book.entries,
      value: editor.sellGross,
      onChanged: (gross) {
        editor.sayGross(gross: gross);
        refresh();
      },
    ),
  ] else
    _cost(l10n, editor),
];

/// What the customer pays, before VAT or with it as the switch under it says; [onChanged] redraws what is worked out from it.
Widget _price(AppLocalizations l10n, ProjectEditorState editor, {VoidCallback? onChanged}) => projectNumberField(
  editor,
  ProjectField.sell,
  projectPriceLabel(l10n, hourly: editor.kind == ProjectKind.time, gross: editor.sellGross),
  // recorder-key-exempt: projectNumberField keys the field by its name
  onChanged: onChanged,
);

/// What the supplier asks, before VAT.
Widget _cost(AppLocalizations l10n, ProjectEditorState editor) => projectNumberField(
  editor,
  ProjectField.cost,
  editor.kind == ProjectKind.time ? l10n.projectsFieldCostHourly : l10n.projectsFieldCost,
  helper: l10n.projectsCostHelper,
);

/// The rates used on the project, one tap filling the work type, the price and whether the VAT is in it.
Widget _rates(AppLocalizations l10n, AppFormat format, ProjectEditorState editor, VoidCallback refresh) => Consumer(
  builder: (context, ref, _) {
    final asked = watchPriceWithVat(ref, editor.book.entries);
    return Wrap(
      children: [
        for (final e in projectRates(editor.book.entriesOf(editor.project)))
          if (e.sell case final price?)
            ActionChip(
              key: ValueKey('project-rate-${e.id}'),
              label: Text(
                [
                  l10n.projectsRate(e.label, projectMoney(format, price)),
                  if (asked && e.sellGross) l10n.standaloneInvoiceLineGrossMark,
                ].join(' '),
              ),
              onPressed: () {
                editor.fields[ProjectField.label].text = e.label;
                editor.fields[ProjectField.sell].text = projectAmountText(price);
                // a business that no longer charges VAT is not asked: its prices have none in them
                editor.sellGross = asked && e.sellGross;
                refresh();
              },
            ),
      ],
    );
  },
);

/// The project the entry is on: one of those that take new work.
Widget _projectPicker(
  AppLocalizations l10n,
  ProjectEditorState editor,
  VoidCallback refresh,
) => AppDropdownField<String>(
  key: const ValueKey('project-field-project'),
  fieldKey: ProjectField.project,
  label: l10n.projectsKindProject,
  value: editor.project,
  items: [for (final p in editor.book.openProjects) (p.id, p.title)],
  onChanged: (v) {
    if (v != editor.project) editor.milestone.clear();
    editor.project = v;
    refresh();
  },
);

/// The day of an entry.
Widget _day(BuildContext context, ProjectEditorState editor, VoidCallback refresh) =>
    ProjectStartField(key: const ValueKey('project-field-day'), editor: editor, label: context.l10n.sessionHoursExceptionDate, onChanged: refresh);

/// How long it lasts and when it starts; a start that may be left out can be taken away again.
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
    _StartButton(key: const ValueKey('project-start'), editor: editor, onChanged: refresh),
    ProjectAlsoPlanned(editor: editor),
    const _TimeProblem(),
  ];
}

/// The hour the entry of [editor] starts at, chosen by a press. Beside a chosen one a symbol takes it away again, where the
/// server knows an event without an hour.
class _StartButton extends StatelessWidget {
  const _StartButton({super.key, required this.editor, required this.onChanged});

  final ProjectEditorState editor;

  /// Told after the hour is kept, to draw the form again.
  final VoidCallback onChanged;

  /// Keeps [at] as the start, null for none: what was wrong with the one before is not said any more.
  void _keep(BuildContext context, TimeOfDay? at) {
    editor.at = at;
    TaskSession.maybeOf(context)?.markChanged();
    FormErrorsScope.maybeOf(context)?.onEdit(ProjectField.at);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final none = switch (editor.kind) {
      ProjectKind.time => l10n.projectsShowOnCalendar,
      _ when editor.knowsTeam => l10n.projectsStartOptional,
      _ => l10n.projectsChooseStart,
    };
    return Row(
      children: [
        Expanded(
          child: TextButton(
            key: const ValueKey('project-field-at'),
            onPressed: () async {
              final t = await showAppTimePicker(
                context: context,
                initialTime: editor.at ?? const TimeOfDay(hour: 9, minute: 0),
              );
              if (t == null || !context.mounted) return;
              _keep(context, t);
            },
            child: Text(switch (editor.at) {
              final at? => appFormatOf(context).timeOfDay(at.hour * 60 + at.minute),
              null => none,
            }),
          ),
        ),
        if (editor.at != null && editor.knowsTeam)
          IconButton(
            key: const ValueKey('project-field-at-remove'),
            tooltip: l10n.projectsStartRemove,
            icon: const Icon(Icons.close),
            onPressed: () => _keep(context, null),
          ),
      ],
    );
  }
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
