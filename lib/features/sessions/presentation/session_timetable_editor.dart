// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the sheet of a timetable entry: the class, who gives it, in which room (none for an online class),
// the day and the time, the duration and the places, the first and the last day, and what the session does on a day the
// clock changes. Saved from the revision read; what the server refused is said in its own words, with the day a clash falls
// on. And the sheet of how many weeks ahead the sessions are made.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/text/collation.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/feature_refusals.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/service_item.dart';
import '../../money/providers/money_providers.dart' show allServicesProvider;
import '../application/session_timetable_commands.dart';
import '../domain/session_resources.dart';
import '../domain/session_timetable.dart';
import '../providers/session_providers.dart';
import 'session_timetable_screen.dart' show timetableSaved;

/// What the timetable's page does: the sheet of an entry, retiring one, and the weeks ahead.
abstract final class TimetableEditor {
  /// The words of a refusal: the server's, with the day it names.
  static String _refusalWords(
    AppLocalizations l10n,
    TimetableRefusal? refusal,
  ) {
    final words =
        FeatureRefusals.wordsFor(l10n, refusal?.code ?? '', refusal?.details) ??
        l10n.sessionSaveFailed;
    return switch (refusal?.day) {
      final day? when day.isNotEmpty => l10n.sessionTimetableRefusedOn(
        words,
        day,
      ),
      _ => words,
    };
  }

  /// Retires [entry] or brings it back.
  static Future<void> setRetired(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    TimetableEntry entry, {
    required bool retired,
  }) async {
    final draft = entry.draft;
    final outcome = await ref
        .read(sessionTimetableCommandsProvider)
        .saveEntry(
          workspaceId,
          TimetableEntryDraft(
            serviceId: draft.serviceId,
            practitionerId: draft.practitionerId,
            roomId: draft.roomId,
            courseSeriesId: draft.courseSeriesId,
            weekday: draft.weekday,
            startMinute: draft.startMinute,
            durationMinutes: draft.durationMinutes,
            bufferBeforeMinutes: draft.bufferBeforeMinutes,
            bufferAfterMinutes: draft.bufferAfterMinutes,
            capacity: draft.capacity,
            validFrom: draft.validFrom,
            validUntil: draft.validUntil,
            dstPolicy: draft.dstPolicy,
            retired: retired,
          ),
          id: entry.id,
          revision: entry.revision,
        );
    if (!context.mounted) return;
    switch (outcome) {
      case (saved: final saved?, refusal: _):
        timetableSaved(context, ref, workspaceId, saved);
      case (saved: null, :final refusal):
        ref.invalidate(sessionTimetableProvider(workspaceId));
        AppSnack.error(context, _refusalWords(context.l10n, refusal));
    }
  }

  /// The sheet of how many weeks ahead the sessions are made.
  static Future<void> openWeeks(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    int weeks,
  ) async {
    final l10n = context.l10n;
    final fields = FormControllers({'weeksAhead': '$weeks'});
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: l10n.sessionTimetableWeeksLabel,
        submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
        submitKey: const ValueKey('session-timetable-weeks-save'),
        onDispose: fields.dispose,
        validate: () => {
          if (int.tryParse(fields.text('weeksAhead')) case final n
              when n == null || n < 1 || n > 52)
            'weeksAhead': l10n.sessionTimetableWeeksRange,
        },
        onSubmit: () async {
          final ok = await ref
              .read(sessionTimetableCommandsProvider)
              .setWeeksAhead(workspaceId, int.parse(fields.text('weeksAhead')));
          ref.invalidate(sessionWeeksAheadProvider(workspaceId));
          return ok || !context.mounted ? null : context.l10n.sessionSaveFailed;
        },
        builder: (context, refresh) => [
          AppTextField(
            key: const ValueKey('session-timetable-weeks-field'),
            controller: fields['weeksAhead'],
            fieldKey: 'weeksAhead',
            label: l10n.sessionTimetableWeeksLabel,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
        ],
      ),
    );
  }

  /// The sheet of a new entry ([held] null) or of [held].
  static Future<void> open(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    TimetableEntry? held,
  ) async {
    final l10n = context.l10n;
    final today = ref.read(clockProvider).now();
    final draft = _Draft.of(held, DateTime(today.year, today.month, today.day));
    final fields = FormControllers({
      'duration': held == null ? '' : '${held.durationMinutes}',
      'capacity': held == null ? '' : '${held.capacity}',
    });
    final format = appFormatOf(context);
    final first = weekStartOf(format);
    final days = [
      for (final (i, h) in weekdayHeaders(format).indexed)
        (weekday: (first - 1 + i) % 7 + 1, name: h.full),
    ];
    TimetableSaved? done;
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: held == null
            ? l10n.sessionTimetableNew
            : l10n.sessionTimetableEdit,
        submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
        submitKey: const ValueKey('session-timetable-save'),
        onDispose: fields.dispose,
        validate: () {
          final made = draft.build(fields);
          final problems = timetableProblems(
            made,
            roomNeeded: draft.roomNeeded,
          );
          return {
            if (problems.contains(TimetableProblem.serviceMissing))
              'service': l10n.sessionTimetableChooseService,
            if (problems.contains(TimetableProblem.practitionerMissing))
              'practitioner': l10n.sessionTimetableChoosePractitioner,
            if (problems.contains(TimetableProblem.roomMissing))
              'room': l10n.sessionTimetableChooseRoom,
            if (problems.contains(TimetableProblem.untilBeforeFrom))
              'until': l10n.sessionTimetableUntilBeforeFrom,
            if (problems.contains(TimetableProblem.capacityOutOfRange))
              'capacity': l10n.sessionTimetableCapacityRange(
                '${TimetableLimits.maxCapacity}',
              ),
            if (problems.contains(TimetableProblem.durationOutOfRange))
              'duration': l10n.sessionTimetableDurationRange(
                '${TimetableLimits.minDurationMinutes}',
                '${TimetableLimits.maxDurationMinutes}',
              ),
          };
        },
        onSubmit: () async {
          final outcome = await ref
              .read(sessionTimetableCommandsProvider)
              .saveEntry(
                workspaceId,
                draft.build(fields),
                id: held?.id,
                revision: held?.revision,
              );
          if (!context.mounted) return null;
          if (outcome.saved case final saved?) {
            done = saved;
            return null;
          }
          return _refusalWords(context.l10n, outcome.refusal);
        },
        builder: (context, refresh) => [
          Consumer(
            builder: (context, ref, _) {
              final services = [
                for (final s
                    in ref.watch(allServicesProvider).value ??
                        const <ServiceItem>[])
                  if ((s.active && s.session.offeredAs == ServiceOffer.klass) ||
                      s.id == draft.serviceId)
                    s,
              ]..sort((a, b) => compareNames(a.name, b.name));
              final practitioners = [
                for (final p
                    in ref
                            .watch(sessionPractitionersProvider(workspaceId))
                            .value ??
                        const <SessionPractitioner>[])
                  if (!p.retired || p.id == draft.practitionerId) p,
              ];
              final rooms = [
                for (final r
                    in ref.watch(sessionRoomsProvider(workspaceId)).value ??
                        const <SessionRoom>[])
                  if (!r.retired || r.id == draft.roomId) r,
              ];
              if (services.isEmpty) {
                return Text(
                  l10n.sessionTimetableNoClasses,
                  key: const ValueKey('session-timetable-no-classes'),
                );
              }
              void pickService(String id) {
                final s = services.firstWhere((s) => s.id == id);
                draft
                  ..serviceId = id
                  ..roomNeeded = s.session.delivery != ServiceDelivery.online;
                if (fields.text('duration').isEmpty &&
                    s.durationMinutes != null) {
                  fields['duration'].text = '${s.durationMinutes}';
                }
                if (fields.text('capacity').isEmpty &&
                    s.session.usualCapacity != null) {
                  fields['capacity'].text = '${s.session.usualCapacity}';
                }
                refresh();
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.sessionTimetableService,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  AppChoiceChips<String>(
                    choices: [
                      for (final s in services)
                        AppChoice(
                          value: s.id,
                          label: s.name,
                          key: ValueKey('session-timetable-service-${s.id}'),
                        ),
                    ],
                    selected: draft.serviceId.isEmpty ? null : draft.serviceId,
                    onSelected: (id) {
                      FormErrorsScope.maybeOf(context)?.onEdit('service');
                      pickService(id);
                    },
                  ),
                  const _ChoiceError('service'),
                  const FormGap(),
                  Text(
                    l10n.sessionTimetablePractitioner,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  AppChoiceChips<String>(
                    choices: [
                      for (final p in practitioners)
                        AppChoice(
                          value: p.id,
                          label: p.displayName,
                          key: ValueKey(
                            'session-timetable-practitioner-${p.id}',
                          ),
                        ),
                    ],
                    selected: draft.practitionerId.isEmpty
                        ? null
                        : draft.practitionerId,
                    onSelected: (id) {
                      FormErrorsScope.maybeOf(context)?.onEdit('practitioner');
                      draft.practitionerId = id;
                      refresh();
                    },
                  ),
                  const _ChoiceError('practitioner'),
                  if (draft.roomNeeded) ...[
                    const FormGap(),
                    Text(
                      l10n.sessionTimetableRoom,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    AppChoiceChips<String>(
                      choices: [
                        for (final r in rooms)
                          AppChoice(
                            value: r.id,
                            label: r.name,
                            key: ValueKey('session-timetable-room-${r.id}'),
                          ),
                      ],
                      selected: draft.roomId,
                      onSelected: (id) {
                        FormErrorsScope.maybeOf(context)?.onEdit('room');
                        draft.roomId = id;
                        refresh();
                      },
                    ),
                    const _ChoiceError('room'),
                  ],
                ],
              );
            },
          ),
          const FormGap(),
          Text(
            l10n.sessionTimetableWeekday,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          AppChoiceChips<int>(
            choices: [
              for (final d in days)
                AppChoice(
                  value: d.weekday,
                  label: d.name,
                  key: ValueKey('session-timetable-day-${d.weekday}'),
                ),
            ],
            selected: draft.weekday,
            onSelected: (d) {
              draft.weekday = d;
              refresh();
            },
          ),
          const FormGap(),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('session-timetable-starts'),
              icon: const Icon(Icons.schedule_outlined),
              label: Text(
                l10n.sessionTimetableStarts(
                  MaterialLocalizations.of(context).formatTimeOfDay(
                    TimeOfDay(
                      hour: draft.startMinute ~/ 60,
                      minute: draft.startMinute % 60,
                    ),
                  ),
                ),
              ),
              onPressed: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(
                    hour: draft.startMinute ~/ 60,
                    minute: draft.startMinute % 60,
                  ),
                );
                if (picked == null) return;
                draft.startMinute = picked.hour * 60 + picked.minute;
                refresh();
              },
            ),
          ),
          AppTextField(
            key: const ValueKey('session-timetable-duration'),
            controller: fields['duration'],
            fieldKey: 'duration',
            label: l10n.sessionTimetableDuration,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          AppTextField(
            key: const ValueKey('session-timetable-capacity'),
            controller: fields['capacity'],
            fieldKey: 'capacity',
            label: l10n.sessionTimetableCapacity,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          AppDateField(
            key: const ValueKey('session-timetable-from'),
            label: l10n.sessionTimetableFrom,
            value: draft.validFrom,
            isRequired: true,
            onChanged: (read) {
              if (read.date case final d?) draft.validFrom = d;
            },
          ),
          AppDateField(
            key: const ValueKey('session-timetable-until'),
            fieldKey: 'until',
            label: l10n.sessionTimetableUntil,
            value: draft.validUntil,
            onChanged: (read) => draft.validUntil = read.date,
          ),
          const FormGap(),
          Text(
            l10n.sessionTimetableClockChange,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          AppChoiceChips<DstPolicy>(
            choices: [
              AppChoice(
                value: DstPolicy.earlier,
                label: l10n.sessionTimetableClockBefore,
                key: const ValueKey('session-timetable-dst-earlier'),
              ),
              AppChoice(
                value: DstPolicy.later,
                label: l10n.sessionTimetableClockAfter,
                key: const ValueKey('session-timetable-dst-later'),
              ),
            ],
            selected: draft.dstPolicy,
            onSelected: (p) {
              draft.dstPolicy = p;
              refresh();
            },
          ),
        ],
      ),
    );
    if (done case final saved? when context.mounted) {
      timetableSaved(context, ref, workspaceId, saved);
    }
  }
}

/// The error a form names for a choice that is not a text field: under its chips, cleared when a choice is made.
class _ChoiceError extends StatelessWidget {
  const _ChoiceError(this.fieldKey);

  final String fieldKey;

  @override
  Widget build(BuildContext context) {
    final error = FormErrorsScope.maybeOf(context)?.errors[fieldKey];
    if (error == null) return const SizedBox.shrink();
    return Text(
      error,
      key: ValueKey('session-timetable-$fieldKey-error'),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    );
  }
}

/// The entry as the sheet holds it while it is open.
class _Draft {
  _Draft.of(TimetableEntry? held, DateTime today)
    : serviceId = held?.serviceId ?? '',
      practitionerId = held?.practitionerId ?? '',
      roomId = held?.roomId,
      roomNeeded = held == null || held.roomId != null,
      weekday = held?.weekday ?? today.weekday,
      startMinute = held?.startMinute ?? 9 * 60,
      validFrom = held?.validFrom ?? today,
      validUntil = held?.validUntil,
      dstPolicy = held?.dstPolicy ?? DstPolicy.earlier,
      _held = held;

  final TimetableEntry? _held;
  String serviceId;
  String practitionerId;
  String? roomId;
  bool roomNeeded;
  int weekday;
  int startMinute;
  DateTime validFrom;
  DateTime? validUntil;
  DstPolicy dstPolicy;

  TimetableEntryDraft build(FormControllers fields) => TimetableEntryDraft(
    serviceId: serviceId,
    practitionerId: practitionerId,
    roomId: roomNeeded ? roomId : null,
    courseSeriesId: _held?.courseSeriesId,
    weekday: weekday,
    startMinute: startMinute,
    durationMinutes: int.tryParse(fields.text('duration')) ?? 0,
    bufferBeforeMinutes: _held?.bufferBeforeMinutes ?? 0,
    bufferAfterMinutes: _held?.bufferAfterMinutes ?? 0,
    capacity: int.tryParse(fields.text('capacity')) ?? 0,
    validFrom: validFrom,
    validUntil: validUntil,
    dstPolicy: dstPolicy,
    retired: _held?.retired ?? false,
  );
}
