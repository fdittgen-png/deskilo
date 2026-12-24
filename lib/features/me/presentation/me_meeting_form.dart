// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- setting a meeting: a new one from the person's calendar, or one they organise, changed. Its title, its day,
// when it starts and ends, where (a place, a link to join at), a note, and its guests. The rules are the domain's
// (meMeetingProblems); a guest the server no longer lets the person invite is said so above the buttons.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/me_meeting_commands.dart';
import '../domain/me_meeting.dart';
import 'me_meeting_guests.dart';

/// The form's fields, by the key each shows its problem under.
const _title = 'title', _place = 'place', _link = 'link', _note = 'note', _times = 'times';

/// Opens the form for a new meeting on [day] or over the [span] drawn on the calendar, or for [meeting] (which the person
/// organises), set through [commands] at the time [now] tells; true when it was set.
Future<bool> showMeMeetingForm(
  BuildContext context,
  MeMeetingCommands commands, {
  required DateTime Function() now,
  DateTime? day,
  ({DateTime start, DateTime end})? span,
  MeMeeting? meeting,
}) {
  final l10n = context.l10n;
  // the times on the person's own wall clock, as their calendar shows them
  final wall = personalFormatOf(context).wall;
  final (start, end) = switch ((meeting, span)) {
    (final m?, _) => (wall(m.startsAt), wall(m.endsAt)),
    (_, final drawn?) => (wall(drawn.start), wall(drawn.end)),
    _ => (_nextHour(wall(now()), day), _nextHour(wall(now()), day).add(meMeetingDefaultLength)),
  };
  final fields = FormControllers({
    _title: meeting?.title ?? '',
    _place: meeting?.place ?? '',
    _link: meeting?.link ?? '',
    _note: meeting?.note ?? '',
  });
  final when = _When(
    DateTime(start.year, start.month, start.day),
    TimeOfDay.fromDateTime(start),
    DateTime(end.year, end.month, end.day),
    TimeOfDay.fromDateTime(end),
  );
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
  // #4943 -- the sheet saves and speaks through its own scope: the page under it may be built again while it is open
  final save = MaterialLocalizations.of(context).saveButtonLabel;
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: meeting == null ? l10n.meMeetingNew : l10n.meMeetingChange,
      submitLabel: save,
      submitKey: const ValueKey('me-meeting-save'),
      onDispose: fields.dispose,
      validate: () => {
        for (final p in meMeetingProblems(draft(), now: now(), keptTimes: kept()))
          _fieldOf(p): _sentenceOf(l10n, p),
      },
      onSubmit: () async {
        final saved = await commands.save(draft(), now: now(), keptTimes: kept());
        final at = ref.context;
        if (!at.mounted) return null;
        return _afterSave(at, saved, guests);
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
            if (read.date case final d?) {
              when.startOn(d);
              refresh();
            }
          },
        ),
        const FormGap(),
        // #4805 -- a meeting may end on another day (a week at most)
        AppDateField(
          key: const ValueKey('me-meeting-end-day'),
          label: l10n.meMeetingEndDay,
          value: when.endDay,
          isRequired: true,
          onChanged: (read) {
            if (read.date case final d?) when.endDay = d;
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
          maxLength: meMeetingMaxLink,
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

/// #4806 -- what a save says: null when saved (with a notice naming the guests the server left out), else the sentence
/// of its refusal, naming the guest it concerns by the name the form shows.
String? _afterSave(BuildContext context, MeMeetingSaveResult saved, List<MeMeetingPerson> guests) {
  final l10n = context.l10n;
  String? nameOf(String? id) => guests.where((g) => g.id == id).firstOrNull?.name;
  final named = nameOf(saved.guest);
  if (saved.outcome == MeMeetingSaved.saved && saved.dropped.isNotEmpty) {
    AppSnack.info(
      context,
      l10n.meMeetingGuestsDropped([for (final id in saved.dropped) nameOf(id) ?? id].join(', ')),
    );
  }
  return switch (saved.outcome) {
    MeMeetingSaved.saved => null,
    MeMeetingSaved.guestUnavailable =>
      named == null ? l10n.meMeetingGuestUnavailable : l10n.meMeetingGuestUnavailableNamed(named),
    MeMeetingSaved.guestInvitationsCap => l10n.meMeetingGuestInvitationsCap(named ?? ''),
    MeMeetingSaved.tooMany => l10n.meMeetingTooMany,
    MeMeetingSaved.past => l10n.meMeetingStartsFromNow,
    MeMeetingSaved.gone => l10n.meMeetingGone,
    // validate() shows a broken rule under its field before this runs
    MeMeetingSaved.broken || MeMeetingSaved.failed => l10n.meMeetingSaveFailed,
  };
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
/// #4805 -- a start and an end, each on its own day: an end before the start is a problem the form shows, never the next
/// day made up.
class _When {
  _When(this.day, this.from, this.endDay, this.to);

  DateTime day;
  TimeOfDay from;
  DateTime endDay;
  TimeOfDay to;

  static DateTime _on(DateTime d, TimeOfDay t) => DateTime(d.year, d.month, d.day, t.hour, t.minute);
  DateTime get start => _on(day, from);
  DateTime get end => _on(endDay, to);

  /// Moves the start to [next] (its day or its time); the meeting keeps its length.
  void moveStart(DateTime next) {
    final length = end.difference(start);
    final moved = next.add(length);
    day = DateTime(next.year, next.month, next.day);
    from = TimeOfDay.fromDateTime(next);
    endDay = DateTime(moved.year, moved.month, moved.day);
    to = TimeOfDay.fromDateTime(moved);
  }

  /// The start's day becomes [d].
  void startOn(DateTime d) => moveStart(_on(d, from));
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
        when.moveStart(_When._on(when.day, picked));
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
