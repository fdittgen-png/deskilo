// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of a member's own time: on which project, the day, the hour it began, how long it took and what was done. What the
// server would refuse is said before it is asked; what it refuses all the same stands at its field.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ConsumerWidget, WidgetRef;

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/decision_waits_labels.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/text/text_limits.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/task_session.dart' show TaskSession;
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/member_time_actions.dart';
import '../application/member_time_refusal.dart';
import '../domain/member_time.dart';
import '../domain/project_dates.dart';
import '../domain/project_time.dart';
import '../providers/member_time_providers.dart';
import 'member_time_words.dart';
import 'project_time_words.dart';
import 'project_words.dart';

/// The tables a member's own time is written to: the entry, and the request that asks for its decision.
const memberTimeTables = ['project_entries', 'events'];

/// Opens the form on [book], for new time or for [again], a time that came back. [today] is the day it is in the business,
/// and [calendar] its clock.
Future<void> openMemberTime(
  BuildContext context, {
  required String workspaceId,
  required MemberTimeBook book,
  required DateTime today,
  required WorkspaceCalendar? calendar,
  MemberTime? again,
}) async {
  final l10n = context.l10n, save = MaterialLocalizations.of(context).saveButtonLabel;
  final editor = _MemberTimeEditor(book, again, today: today, calendar: calendar);
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: again == null ? l10n.memberTimeRecord : l10n.memberTimeCorrect,
      submitLabel: save,
      submitKey: const ValueKey('member-time-save'),
      onDispose: editor.fields.dispose,
      validate: () => editor.problems(l10n),
      refusedFields: () => editor.refused,
      onSubmit: () => _file(ref, workspaceId, editor),
      builder: (context, refresh) => _fields(context, editor, refresh),
    ),
  );
}

/// Files what [editor] holds. Null once the server has it; else what to say in the form.
Future<String?> _file(WidgetRef ref, String workspaceId, _MemberTimeEditor editor) {
  final l10n = ref.context.l10n;
  editor.refused = const {};
  return guardSave(
    domain: 'projects',
    message: 'member time save failed',
    requestId: editor.filing.id,
    saves: SavedTables(ref, memberTimeTables),
    problem: (e) {
      if (memberTimeRefused(e) case (final field, final problem)) {
        editor.refused = {field.name: memberTimeProblemText(l10n, field, problem)};
      }
      return memberTimeFailureText(l10n, e);
    },
    action: () => ref.read(memberTimeActionsProvider).save(workspaceId, editor.draft, editor.filing),
  );
}

/// What is typed so far.
class _MemberTimeEditor {
  _MemberTimeEditor(this.book, MemberTime? again, {required this.today, required this.calendar})
    : filing = again == null ? MemberTimeFiling.fresh() : MemberTimeFiling.of(again),
      isNew = again == null,
      fields = FormControllers({
        MemberTimeField.minutes.name: again == null ? '' : projectTimeInput(again.minutes),
        MemberTimeField.label.name: again?.label ?? '',
      }),
      day = again == null ? today : DateTime.parse(again.day),
      // the only project there is needs no choice
      projectId = again?.project ?? (book.open.length == 1 ? book.open.single.id : null) {
    if (again?.atTime case final start?) at = TimeOfDay.fromDateTime(projectWall(calendar, start));
  }

  final MemberTimeBook book;
  final MemberTimeFiling filing;

  /// Whether it is new time: what came back stays on its project.
  final bool isNew;
  final DateTime today;
  final WorkspaceCalendar? calendar;
  final FormControllers fields;
  DateTime? day;
  TimeOfDay? at;
  String? projectId;

  /// What the server refused at the last press, by field.
  FieldErrors refused = const {};

  /// The length typed, in minutes; null while it is none.
  int? get minutes => readProjectMinutes(fields.text(MemberTimeField.minutes.name));

  /// The moment the work began; null where no hour is chosen.
  DateTime? get start => switch ((day, at)) {
    (final day?, final at?) => projectAt(calendar, day, at.hour, at.minute),
    _ => null,
  };

  /// Whether the hour chosen is on the clock of the day: where the clocks go forward one is left out.
  bool get _hourExists => switch ((day, at, start)) {
    (final day?, final at?, final start?) =>
      projectWall(calendar, start) == DateTime(day.year, day.month, day.day, at.hour, at.minute),
    _ => true,
  };

  /// The day the work ended on; one that ends at midnight belongs to the day before. Null without an hour.
  String? get _lastDay => switch ((start, minutes)) {
    (final start?, final minutes?) => projectDay(projectWall(calendar, start.add(Duration(minutes: minutes - 1)))),
    _ => null,
  };

  /// What is wrong with what was typed, by the field that shows it.
  FieldErrors problems(AppLocalizations l10n) {
    final day = this.day;
    if (day == null) return {MemberTimeField.day.name: l10n.projectsRequired};
    final input = (
      project: book.project(projectId),
      day: projectDay(day),
      hourExists: _hourExists,
      lastDay: _lastDay,
      minutesText: fields.text(MemberTimeField.minutes.name),
      minutes: minutes,
      label: fields.text(MemberTimeField.label.name),
    );
    return {
      for (final MapEntry(key: field, value: problem) in memberTimeProblems(input, today: projectDay(today)).entries)
        field.name: memberTimeProblemText(l10n, field, problem),
    };
  }

  /// The time as typed, once nothing is wrong with it.
  MemberTimeDraft get draft => MemberTimeDraft(
    id: filing.id,
    project: projectId!,
    day: projectDay(day!),
    atTime: start,
    minutes: minutes!,
    label: fields.text(MemberTimeField.label.name).trim(),
  );
}

/// The form's fields over [editor]; [refresh] draws them again after a choice.
List<Widget> _fields(BuildContext context, _MemberTimeEditor editor, VoidCallback refresh) {
  final l10n = context.l10n;
  final offered = [
    for (final p in editor.book.projects)
      if (editor.isNew ? p.open : p.id == editor.projectId) (p.id, p.title),
  ];
  return [
    AppDropdownField<String>(
      key: const ValueKey('member-time-project'),
      fieldKey: MemberTimeField.project.name,
      label: l10n.projectsKindProject,
      value: editor.projectId,
      items: offered,
      onChanged: (id) {
        editor.projectId = id;
        refresh();
      },
    ),
    const FormGap(),
    AppDateField(
      key: const ValueKey('member-time-day'),
      fieldKey: MemberTimeField.day.name,
      label: l10n.calendarDay,
      value: editor.day,
      isRequired: true,
      onChanged: (read) {
        editor.day = read.date;
        refresh();
      },
    ),
    const FormGap(),
    _StartField(key: const ValueKey('member-time-start'), editor: editor, onChanged: refresh),
    const FormGap(),
    AppTextField(
      key: const ValueKey('member-time-minutes'),
      controller: editor.fields[MemberTimeField.minutes.name],
      fieldKey: MemberTimeField.minutes.name,
      label: l10n.projectsFieldDuration,
      helper: projectTimeReading(l10n, appFormatOf(context), editor.fields.text(MemberTimeField.minutes.name)),
      onChanged: (_) => refresh(),
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('member-time-label'),
      controller: editor.fields[MemberTimeField.label.name],
      fieldKey: MemberTimeField.label.name,
      label: l10n.memberTimeWork,
      maxLength: TextLimits.projectTimeWords,
      maxLines: null,
      textCapitalization: TextCapitalization.sentences,
    ),
    const _Deciders(),
  ];
}

/// Under the fields: who can decide the time once it is sent. Nothing where it counts at once or the rule is not read.
class _Deciders extends ConsumerWidget {
  const _Deciders();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deciders = ref.watch(memberTimeDecidersProvider), l10n = context.l10n;
    if (deciders == null) return const SizedBox.shrink();
    final (:alone, :who, :more) = deciders;
    final people = decisionPeople(l10n, (who: who, more: more), filming: ref.watch(recordingPrivacyProvider));
    return Padding(
      key: const ValueKey('member-time-deciders'),
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Text(
        alone
            ? l10n.ruleOnlyYou
            : people.isEmpty
            ? l10n.decideNobody
            : l10n.ruleCanDecideNow(people),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

/// Asks for the hour the work began, from [at] or nine o'clock.
@visibleForTesting
Future<TimeOfDay?> pickMemberTimeStart(BuildContext context, TimeOfDay? at) =>
    showAppTimePicker(context: context, initialTime: at ?? const TimeOfDay(hour: 9, minute: 0));

/// The hour the work began, chosen by a press and taken away by another; its problem stands under it.
class _StartField extends StatelessWidget {
  const _StartField({super.key, required this.editor, required this.onChanged});

  final _MemberTimeEditor editor;

  /// Told after the hour is kept, to draw the form again.
  final VoidCallback onChanged;

  /// Keeps [at] as the hour, null for none; what was wrong with the one before is not said any more.
  void _keep(BuildContext context, TimeOfDay? at) {
    editor.at = at;
    TaskSession.maybeOf(context)?.markChanged();
    FormErrorsScope.maybeOf(context)?.onEdit(MemberTimeField.atTime.name);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final problem = FormErrorsScope.maybeOf(context)?.errors[MemberTimeField.atTime.name];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextButton.icon(
                key: const ValueKey('member-time-at'),
                icon: const Icon(Icons.schedule_outlined),
                label: Text(editor.at?.format(context) ?? l10n.projectsStartOptional),
                onPressed: () async {
                  final chosen = await pickMemberTimeStart(context, editor.at);
                  if (chosen != null && context.mounted) _keep(context, chosen);
                },
              ),
            ),
            if (editor.at != null)
              IconButton(
                key: const ValueKey('member-time-at-remove'),
                tooltip: l10n.projectsStartRemove,
                icon: const Icon(Icons.close),
                onPressed: () => _keep(context, null),
              ),
          ],
        ),
        if (problem != null)
          Text(
            problem,
            key: const ValueKey('member-time-at-problem'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }
}
