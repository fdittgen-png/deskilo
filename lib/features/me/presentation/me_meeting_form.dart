// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- setting a meeting: a new one from the person's calendar, or one they organise, changed. Its title, its day,
// when it starts and ends, where (a place, a link to join at), a note, and its guests. The rules are the domain's
// (meMeetingProblems); a guest the server no longer lets the person invite is said so above the buttons.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/me_meeting_commands.dart';
import '../domain/me_meeting.dart';
import 'me_meeting_guests.dart';

/// The form's fields, by the key each shows its problem under.
const _title = 'title', _place = 'place', _link = 'link', _note = 'note', _times = 'times';

/// Opens the form for a new meeting on [day], or for [meeting] (which the person organises), set through [commands] at
/// the time [now] tells; true when it was set.
Future<bool> showMeMeetingForm(
  BuildContext context,
  MeMeetingCommands commands, {
  required DateTime Function() now,
  DateTime? day,
  MeMeeting? meeting,
}) {
  final l10n = context.l10n;
  // the times on the person's own wall clock, as their calendar shows them
  final wall = personalFormatOf(context).wall;
  final start = meeting == null ? _nextHour(wall(now()), day) : wall(meeting.startsAt);
  final end = meeting == null ? start.add(meMeetingDefaultLength) : wall(meeting.endsAt);
  final fields = FormControllers({
    _title: meeting?.title ?? '',
    _place: meeting?.place ?? '',
    _link: meeting?.link ?? '',
    _note: meeting?.note ?? '',
  });
  final when = _When(DateTime(start.year, start.month, start.day), TimeOfDay.fromDateTime(start), TimeOfDay.fromDateTime(end));
  var guests = [for (final g in meeting?.guests ?? const <MeMeetingPerson>[]) if (g.id.isNotEmpty) g];
  MeMeetingDraft draft() => MeMeetingDraft(
    id: meeting?.id,
    title: fields[_title].text,
    startsAt: when.start,
    endsAt: when.end,
    place: fields[_place].text,
    link: fields[_link].text,
    note: fields[_note].text,
    guests: [for (final g in guests) g.id],
  );
  bool kept() => meeting != null && when.start == start && when.end == end;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: meeting == null ? l10n.meMeetingNew : l10n.meMeetingChange,
      submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
      submitKey: const ValueKey('me-meeting-save'),
      onDispose: fields.dispose,
      validate: () => {
        for (final p in meMeetingProblems(draft(), now: now(), keptTimes: kept()))
          _fieldOf(p): _sentenceOf(l10n, p),
      },
      onSubmit: () async {
        final saved = await commands.save(draft(), now: now(), keptTimes: kept());
        return switch (saved) {
          MeMeetingSaved.saved => null,
          MeMeetingSaved.guestUnavailable => l10n.meMeetingGuestUnavailable,
          // validate() shows a broken rule under its field before this runs
          MeMeetingSaved.broken || MeMeetingSaved.failed => l10n.meMeetingSaveFailed,
        };
      },
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('me-meeting-title'),
          controller: fields[_title],
          fieldKey: _title,
          label: l10n.meMeetingTitle,
          maxLength: meMeetingMaxTitle,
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
        // recorder-key-exempt: a data callback; its two time buttons carry keys
        _Times(when: when, onChanged: refresh),
        const FormGap(),
        AppTextField(
          key: const ValueKey('me-meeting-place'),
          controller: fields[_place],
          fieldKey: _place,
          label: l10n.meMeetingPlace,
          maxLength: meMeetingMaxPlace,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('me-meeting-link'),
          controller: fields[_link],
          fieldKey: _link,
          label: l10n.meMeetingLink,
          helper: l10n.meMeetingLinkHelp,
          keyboardType: TextInputType.url,
          autofillHints: const [AutofillHints.url],
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('me-meeting-note'),
          controller: fields[_note],
          fieldKey: _note,
          label: l10n.meMeetingNote,
          maxLines: 4,
          maxLength: meMeetingMaxNote,
        ),
        const FormGap(),
        MeMeetingGuests(
          guests: guests,
          // recorder-key-exempt: a data callback; its chips and its button carry keys
          onChanged: (next) {
            guests = next;
            refresh();
          },
        ),
      ],
    ),
  );
}

/// The next whole hour after [wallNow] (the person's wall clock), on [day] when one is given and is not today.
DateTime _nextHour(DateTime wallNow, DateTime? day) {
  final next = DateTime(wallNow.year, wallNow.month, wallNow.day, wallNow.hour + 1);
  if (day == null || (day.year == next.year && day.month == next.month && day.day == next.day)) return next;
  return DateTime(day.year, day.month, day.day, next.hour);
}

String _fieldOf(MeMeetingProblem p) => switch (p) {
  MeMeetingProblem.starts || MeMeetingProblem.ends => _times,
  MeMeetingProblem.guests => meMeetingGuestsField,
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
    return at.isAfter(start) ? at : DateTime(day.year, day.month, day.day + 1, to.hour, to.minute);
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
    final problem = FormErrorsScope.maybeOf(context)?.errors[_times];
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
