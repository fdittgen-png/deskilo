// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- setting a meeting: a new one from the person's calendar, or one they organise, changed. Its title, its day,
// when it starts and ends, where (a place, a link to join at), a note, and its guests. The rules are the domain's
// (meMeetingProblems); a guest the server no longer lets the person invite is said so above the buttons.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/me_meeting.dart';
import '../providers/me_calendar_providers.dart';
import 'me_meeting_guests.dart';

/// Opens the form for a new meeting on [day], or for [meeting] (which the person organises); true when it was set.
Future<bool> showMeMeetingForm(BuildContext context, WidgetRef ref, {DateTime? day, MeMeeting? meeting}) {
  final l10n = context.l10n;
  final now = ref.read(clockProvider).now();
  final start = meeting?.startsAt.toLocal() ?? _nextHour(now, day);
  final end = meeting?.endsAt.toLocal() ?? start.add(const Duration(hours: 1));
  final fields = FormControllers({
    'title': meeting?.title ?? '',
    'place': meeting?.place ?? '',
    'link': meeting?.link ?? '',
    'note': meeting?.note ?? '',
  });
  final when = _When(DateTime(start.year, start.month, start.day), TimeOfDay.fromDateTime(start), TimeOfDay.fromDateTime(end));
  var guests = [for (final g in meeting?.guests ?? const <MeMeetingPerson>[]) if (g.id.isNotEmpty) g];
  MeMeetingDraft draft() => MeMeetingDraft(
    id: meeting?.id,
    title: fields['title'].text,
    startsAt: when.start,
    endsAt: when.end,
    place: fields['place'].text,
    link: fields['link'].text,
    note: fields['note'].text,
    guests: [for (final g in guests) g.id],
  );
  bool kept() => meeting != null && when.start == meeting.startsAt.toLocal() && when.end == meeting.endsAt.toLocal();
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: meeting == null ? l10n.meMeetingNew : l10n.meMeetingChange,
      submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
      submitKey: const ValueKey('me-meeting-save'),
      onDispose: fields.dispose,
      validate: () => {
        for (final p in meMeetingProblems(draft(), now: ref.read(clockProvider).now(), keptTimes: kept()))
          _fieldOf(p): _sentenceOf(l10n, p),
      },
      onSubmit: () async {
        try {
          await ref.read(meMeetingCommandsProvider).save(draft(), now: ref.read(clockProvider).now(), keptTimes: kept());
          return null;
        } on PostgrestException catch (e, st) {
          TraceLogger.instance.error('me', 'meeting save refused', error: e, stackTrace: st);
          return e.code == 'DKN03' ? l10n.meMeetingGuestUnavailable : l10n.meMeetingSaveFailed;
        } on Object catch (e, st) {
          TraceLogger.instance.error('me', 'meeting save failed', error: e, stackTrace: st);
          return l10n.meMeetingSaveFailed;
        }
      },
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('me-meeting-title'),
          controller: fields['title'],
          fieldKey: 'title',
          label: l10n.meMeetingTitle,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
        ),
        const FormGap(),
        AppDateField(
          key: const ValueKey('me-meeting-day'),
          label: l10n.meMeetingDay,
          value: when.day,
          isRequired: true,
          onChanged: (read) {
            if (read.date case final d?) when.day = d;
          },
        ),
        const FormGap(),
        _Times(when: when, onChanged: refresh),
        const FormGap(),
        AppTextField(
          key: const ValueKey('me-meeting-place'),
          controller: fields['place'],
          fieldKey: 'place',
          label: l10n.meMeetingPlace,
          maxLength: 200,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('me-meeting-link'),
          controller: fields['link'],
          fieldKey: 'link',
          label: l10n.meMeetingLink,
          helper: l10n.meMeetingLinkHelp,
          keyboardType: TextInputType.url,
          autofillHints: const [AutofillHints.url],
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('me-meeting-note'),
          controller: fields['note'],
          fieldKey: 'note',
          label: l10n.meMeetingNote,
          maxLines: 4,
          maxLength: 2000,
        ),
        const FormGap(),
        MeMeetingGuests(
          guests: guests,
          onChanged: (next) {
            guests = next;
            refresh();
          },
        ),
      ],
    ),
  );
}

/// The next whole hour after [now], on [day] when one is given and is not today.
DateTime _nextHour(DateTime now, DateTime? day) {
  final local = now.toLocal();
  final next = DateTime(local.year, local.month, local.day, local.hour + 1);
  if (day == null || (day.year == next.year && day.month == next.month && day.day == next.day)) return next;
  return DateTime(day.year, day.month, day.day, next.hour);
}

String _fieldOf(MeMeetingProblem p) => switch (p) {
  MeMeetingProblem.starts || MeMeetingProblem.ends => 'times',
  _ => p.name,
};

String _sentenceOf(AppLocalizations l10n, MeMeetingProblem p) => switch (p) {
  MeMeetingProblem.title => l10n.meMeetingTitleNeeded,
  MeMeetingProblem.ends => l10n.meMeetingEndsAfter,
  MeMeetingProblem.starts => l10n.meMeetingStartsFromNow,
  MeMeetingProblem.link => l10n.meMeetingLinkHttps,
  MeMeetingProblem.place || MeMeetingProblem.note => l10n.meMeetingTooLong,
  MeMeetingProblem.guests => l10n.meMeetingTooManyGuests,
};

/// The meeting's day and its start and end, in the person's own time.
class _When {
  _When(this.day, this.from, this.to);

  DateTime day;
  TimeOfDay from;
  TimeOfDay to;

  DateTime _at(TimeOfDay t) => DateTime(day.year, day.month, day.day, t.hour, t.minute);
  DateTime get start => _at(from);

  /// An end at or before the start is the next day's (a meeting past midnight).
  DateTime get end {
    final at = _at(to);
    return at.isAfter(start) ? at : at.add(const Duration(days: 1));
  }
}

/// When the meeting starts and ends: two times, each opening the clock.
class _Times extends StatelessWidget {
  const _Times({required this.when, required this.onChanged});

  final _When when;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final words = MaterialLocalizations.of(context);
    final problem = FormErrorsScope.maybeOf(context)?.errors['times'];
    Future<void> pick({required bool start}) async {
      final picked = await showAppTimePicker(context: context, initialTime: start ? when.from : when.to);
      if (picked == null) return;
      if (start) {
        // the meeting keeps its length when its start moves
        final length = when.end.difference(when.start);
        when.from = picked;
        when.to = TimeOfDay.fromDateTime(when.start.add(length));
      } else {
        when.to = picked;
      }
      onChanged();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('me-meeting-starts'),
              icon: const Icon(Icons.schedule_outlined),
              label: Text(l10n.meMeetingStartsAt(words.formatTimeOfDay(when.from))),
              onPressed: () => pick(start: true),
            ),
            OutlinedButton.icon(
              key: const ValueKey('me-meeting-ends'),
              icon: const Icon(Icons.schedule_outlined),
              label: Text(l10n.meMeetingEndsAt(words.formatTimeOfDay(when.to))),
              onPressed: () => pick(start: false),
            ),
          ],
        ),
        if (problem != null)
          Text(problem, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ],
    );
  }
}
