// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of a member's own time: on which project, the day, the hour it began, how long it took and what was done. What the
// server would refuse is said before it is asked; what it refuses all the same stands at its field.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ConsumerWidget, WidgetRef;

import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/decision_waits_labels.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/text/text_limits.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/task_session.dart' show TaskSession;
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/member_time_actions.dart';
import '../application/member_time_refusal.dart';
import '../application/time_draft_keeper.dart';
import '../domain/member_time.dart';
import '../domain/project_dates.dart';
import '../domain/project_time.dart';
import '../domain/time_draft.dart';
import '../providers/member_time_providers.dart';
import '../providers/time_draft_providers.dart';
import 'member_time_rate.dart';
import 'member_time_words.dart';
import 'member_timer_changes.dart';
import 'project_time_words.dart';
import 'project_words.dart';

/// The tables a member's own time is written to: the entry, and the request that asks for its decision.
const memberTimeTables = ['project_entries', 'events'];

/// The day it is in the business, and its clock.
typedef MemberTimeClock = ({DateTime today, WorkspaceCalendar? calendar});

/// Opens the form on [book], for new time, for [again], a time that came back, or for [timed], what the timer measured. The
/// draft goes once the server has it.
Future<void> openMemberTime(
  BuildContext context, {
  required String workspaceId,
  required MemberTimeBook book,
  required MemberTimeClock clock,
  MemberTime? again,
  TimeDraft? timed,
}) async {
  final l10n = context.l10n, save = MaterialLocalizations.of(context).saveButtonLabel;
  final editor = _MemberTimeEditor(book, clock, again: again, timed: timed);
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: again == null ? l10n.memberTimeRecord : l10n.memberTimeCorrect,
      submitLabel: save,
      submitKey: const ValueKey('member-time-save'),
      onDispose: editor.fields.dispose,
      validate: () => editor.problems(l10n),
      refusedFields: () => editor.refused,
      remedy: () => switch (editor.unrated) {
        final project? => (
          label: l10n.projectTeamRateSet,
          key: const ValueKey('member-time-set-rate'),
          run: () => _setRate(ref, workspaceId, editor, project),
        ),
        null => null,
      },
      onSubmit: () => _file(ref, workspaceId, editor),
      builder: (context, refresh) => _fields(context, editor, refresh),
    ),
  );
}

/// Files what [editor] holds. Null once the server has it; else what to say in the form.
Future<String?> _file(WidgetRef ref, String workspaceId, _MemberTimeEditor editor) async {
  final l10n = ref.context.l10n, timer = ref.read(timeDraftsProvider(workspaceId).notifier);
  final joins = ref.read(joinsProjectsProvider);
  editor
    ..refused = const {}
    ..unrated = null;
  String? refusal;
  final said = await guardSave(
    domain: 'projects',
    message: 'member time save failed',
    requestId: editor.filing.id,
    saves: SavedTables(ref, memberTimeTables),
    problem: (e) {
      if (memberTimeRefused(e) case (final field, final problem)) {
        editor.refused = {field.name: memberTimeProblemText(l10n, field, problem)};
      }
      if (joins && memberTimeWithoutRate(e)) editor.unrated = editor.book.project(editor.projectId);
      final words = memberTimeFailureText(l10n, e, joins: joins);
      // an answer that did not come refused nothing
      if (!writeMayBeSaved(e)) refusal = editor.refused.values.firstOrNull ?? words;
      return words;
    },
    action: () => ref.read(memberTimeActionsProvider).save(workspaceId, editor.draft, editor.filing),
  );
  if (editor.timed != null) await _keepUp(timer, editor, saved: said == null, refusal: refusal);
  return said;
}

/// Asks for the rate that [project] missed when [editor] was filed; everything typed stays as it is. Null once it is set.
Future<String?> _setRate(WidgetRef ref, String workspaceId, _MemberTimeEditor editor, MemberProject project) async {
  final timer = ref.read(timeDraftsProvider(workspaceId).notifier);
  final said = await setOwnRate(ref, workspaceId, project: project, stays: ref.context.l10n.memberTimeNoRateOwn);
  if (said != null) return said;
  editor.unrated = null;
  if (editor.timed case final timed?) await _follow(() => timer.settle((d) => d.unrefused(timed.id)));
  return null;
}

/// Lets the draft of the timer follow what came of the Save of [editor]: it goes once it is [saved], and keeps the words of a
/// [refusal]; one for a rate also keeps the project and the work as typed, for its rate is asked for there too. A device that cannot do it now is no failure of the Save: the draft is recognized when the page is read.
Future<void> _keepUp(
  TimeDraftsNotifier timer,
  _MemberTimeEditor editor, {
  required bool saved,
  required String? refusal,
}) async {
  if (!saved && refusal == null) return;
  final id = editor.filing.id, label = editor.fields.text(MemberTimeField.label.name);
  await _follow(
    () => timer.settle(
      (d) => saved
          ? d.without({id})
          : switch (editor.unrated) {
              final project? => d.describe(id, project: project.id, label: label),
              null => d,
            }.refused(id, refusal!),
    ),
  );
}

/// Runs [change] on the drafts of the device; one it cannot make now is left in the trace.
Future<void> _follow(Future<void> Function() change) async {
  try {
    await change();
  } on TimeDraftRefusal catch (e, st) {
    TraceLogger.instance.warn('projects', 'the draft did not follow its save', error: e, stackTrace: st);
  }
}

/// Asks for which project the timer [draft] runs and what is done; both may stay open until it is saved.
Future<void> openTimerWords(
  BuildContext context, {
  required String workspaceId,
  required MemberTimeBook book,
  required TimeDraft draft,
}) async {
  final l10n = context.l10n, save = MaterialLocalizations.of(context).saveButtonLabel;
  final editor = _MemberTimeEditor(book, (today: draft.start, calendar: null), timed: draft);
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.memberTimerDescribe,
      submitLabel: save,
      submitKey: const ValueKey('member-timer-described'),
      onDispose: editor.fields.dispose,
      validate: () => const {},
      onSubmit: () => _describe(ref, workspaceId, draft, editor),
      builder: (context, refresh) => [
        if (book.open.isNotEmpty) ...[_projectField(context, editor, refresh), const FormGap()],
        _workField(context, editor),
      ],
    ),
  );
}

/// Keeps what [editor] says of the timer [draft] on the device. Null once it is kept; else what to say in the form.
Future<String?> _describe(WidgetRef ref, String workspaceId, TimeDraft draft, _MemberTimeEditor editor) async {
  final l10n = ref.context.l10n;
  var done = true;
  final said = await guardSave(
    domain: 'projects',
    message: 'timer describe failed',
    problem: (e) => timerFailureText(l10n, e),
    action: () async => done = await ref
        .read(timeDraftsProvider(workspaceId).notifier)
        .change(
          (d) => d.describe(
            draft.id,
            project: editor.projectId ?? draft.project,
            label: editor.fields.text(MemberTimeField.label.name),
          ),
        ),
  );
  return done ? said : l10n.memberTimerElsewhere;
}

/// What is typed so far.
class _MemberTimeEditor {
  /// The editor of new time, or of what [again] or [timed] says already.
  _MemberTimeEditor(this.book, this.clock, {MemberTime? again, this.timed})
    : filing = switch ((again, timed)) {
        (final again?, _) => MemberTimeFiling.of(again),
        (_, final timed?) => MemberTimeFiling.timed(timed.id),
        _ => MemberTimeFiling.fresh(),
      },
      isNew = again == null,
      projectId = again?.project ?? _openProject(book, timed?.project),
      fields = FormControllers({MemberTimeField.minutes.name: '', MemberTimeField.label.name: ''}) {
    fields[MemberTimeField.label.name].text = again?.label ?? timed?.label ?? '';
    final span = again?.span ?? timed?.span(calendar);
    if (span == null) {
      day = clock.today;
      return;
    }
    day = DateTime.parse(span.day);
    if (!lengthUnknown) fields[MemberTimeField.minutes.name].text = projectTimeInput(span.minutes);
    _given = _toTheMinute(span.at);
    if (_given case final start?) at = TimeOfDay.fromDateTime(projectWall(calendar, start));
  }

  /// The project [id] where it takes time still, or the only one that does: it needs no choice.
  static String? _openProject(MemberTimeBook book, String? id) =>
      (book.open.where((p) => p.id == id).firstOrNull ?? (book.open.length == 1 ? book.open.single : null))?.id;

  /// [at] without its seconds: the form knows hours and minutes.
  static DateTime? _toTheMinute(DateTime? at) =>
      at?.subtract(Duration(seconds: at.second, milliseconds: at.millisecond, microseconds: at.microsecond));

  final MemberTimeBook book;
  final MemberTimeFiling filing;

  /// Whether it is new time: what came back stays on its project.
  final bool isNew;

  /// What the timer measured; its draft on the device follows what comes of Save.
  final TimeDraft? timed;

  /// Whether it was timed with a clock that was set back: how long it took is asked.
  bool get lengthUnknown => timed?.lengthUnknown ?? false;
  final MemberTimeClock clock;
  final FormControllers fields;

  /// The moment it is said to have begun when the form opens. Kept beside the hour, for the night the clocks go back has one
  /// hour twice.
  DateTime? _given;
  DateTime? day;
  TimeOfDay? at;
  String? projectId;

  /// What the server refused at the last press, by field.
  FieldErrors refused = const {};

  /// The project the last press was refused on because the person has no rate there, where they may set it themselves.
  MemberProject? unrated;

  WorkspaceCalendar? get calendar => clock.calendar;

  /// The length typed, in minutes; null while it is none.
  int? get minutes => readProjectMinutes(fields.text(MemberTimeField.minutes.name));

  /// The moment the work began; null where no hour is chosen.
  DateTime? get start {
    final day = this.day, at = this.at, given = _given;
    if (day == null || at == null) return null;
    final asked = DateTime(day.year, day.month, day.day, at.hour, at.minute);
    return given != null && projectWall(calendar, given) == asked ? given : projectAt(calendar, day, at.hour, at.minute);
  }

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
      for (final MapEntry(key: field, value: problem) in memberTimeProblems(input, today: projectDay(clock.today)).entries)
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
  final l10n = context.l10n, length = editor.fields.text(MemberTimeField.minutes.name);
  return [
    _projectField(context, editor, refresh),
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
      helper: editor.lengthUnknown && length.trim().isEmpty
          ? l10n.memberTimerClockBack
          : projectTimeReading(l10n, appFormatOf(context), length),
      onChanged: (_) => refresh(),
    ),
    const FormGap(),
    _workField(context, editor),
    const _Deciders(),
  ];
}

/// The project of [editor], chosen among those that take time.
Widget _projectField(BuildContext context, _MemberTimeEditor editor, VoidCallback refresh) {
  final offered = [
    for (final p in editor.book.projects)
      if (editor.isNew ? p.open : p.id == editor.projectId) (p.id, p.title),
  ];
  return AppDropdownField<String>(
    key: const ValueKey('member-time-project'),
    fieldKey: MemberTimeField.project.name,
    label: context.l10n.projectsKindProject,
    value: editor.projectId,
    items: offered,
    onChanged: (id) {
      editor.projectId = id;
      refresh();
    },
  );
}

/// What was done, in the words of the person.
Widget _workField(BuildContext context, _MemberTimeEditor editor) => AppTextField(
  key: const ValueKey('member-time-label'),
  controller: editor.fields[MemberTimeField.label.name],
  fieldKey: MemberTimeField.label.name,
  label: context.l10n.memberTimeWork,
  maxLength: TextLimits.projectTimeWords,
  maxLines: null,
  textCapitalization: TextCapitalization.sentences,
);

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
