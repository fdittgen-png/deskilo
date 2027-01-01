// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- setting a meeting: a new one from the person's calendar, or one they organise, changed. Its title, its day,
// when it starts and ends, where (a place, a link to join at), a note, and its guests. The rules are the domain's
// (meMeetingProblems); a guest the server no longer lets the person invite is said so above the buttons.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/task_session.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/me_meeting_commands.dart';
import '../domain/me_meeting.dart';
import 'me_meeting_guests.dart';

/// The form's fields, by the key each shows its problem under.
const _title = 'title', _place = 'place', _link = 'link', _note = 'note', _times = 'times';

/// A meeting to change, which the person organises. [readAgain] is told when the form read it again: what shows the meeting
/// under the form does so too, also when the form is left without saving.
typedef MeMeetingToChange = ({MeMeeting meeting, VoidCallback readAgain});

/// Opens the form for a new meeting on [day] or over the [span] drawn on the calendar, or for one [toChange], set through
/// [commands] at the time [now] tells; true when it was set.
Future<bool> showMeMeetingForm(
  BuildContext context,
  MeMeetingCommands commands, {
  required DateTime Function() now,
  DateTime? day,
  ({DateTime start, DateTime end})? span,
  MeMeetingToChange? toChange,
}) {
  final l10n = context.l10n, meeting = toChange?.meeting;
  // the times on the person's own wall clock, as their calendar shows them
  final wall = personalFormatOf(context).wall;
  final (start, end) = switch ((meeting, span)) {
    (final m?, _) => (wall(m.startsAt), wall(m.endsAt)),
    (_, final drawn?) => (wall(drawn.start), wall(drawn.end)),
    _ => (_nextHour(wall(now()), day), _nextHour(wall(now()), day).add(meMeetingDefaultLength)),
  };
  final open = _OpenForm(meeting, start, end, wall, toChange?.readAgain);
  final fields = open.fields, when = open.when;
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
        for (final p in meMeetingProblems(open.draft(), now: now(), keptTimes: open.kept))
          _fieldOf(p): _sentenceOf(l10n, p),
      },
      onSubmit: () async {
        final saved = await commands.save(open.draft(), now: now(), keptTimes: open.kept);
        open.changed = saved.outcome == MeMeetingSaved.changedMeanwhile;
        final at = ref.context;
        if (!at.mounted) return null;
        return _afterSave(at, saved, open.guests);
      },
      remedy: () => open.remedy(ref.context, commands),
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
          guests: open.guests,
          // recorder-key-exempt: a data callback; its chips and its button carry keys
          onChanged: (next) {
            open.guests = next;
            refresh();
          },
        ),
      ],
    ),
  );
}

/// What the open form holds: its fields, its times, its guests, and the meeting it changes as that was read last.
class _OpenForm {
  _OpenForm(this.current, this.start, this.end, this.wall, this.readAgain)
    : fields = FormControllers({
        _title: current?.title ?? '',
        _place: current?.place ?? '',
        _link: current?.link ?? '',
        _note: current?.note ?? '',
      }),
      when = _When(
        DateTime(start.year, start.month, start.day),
        TimeOfDay.fromDateTime(start),
        DateTime(end.year, end.month, end.day),
        TimeOfDay.fromDateTime(end),
      ),
      guests = _guestsOf(current);

  /// The meeting being changed, as it was read last; null for a new one.
  MeMeeting? current;

  /// The times the form opened with, or those of the meeting read again.
  DateTime start, end;

  /// An instant on the person's own clock.
  final DateTime Function(DateTime) wall;

  /// Told when the meeting was read again.
  final VoidCallback? readAgain;
  final FormControllers fields;
  final _When when;
  List<MeMeetingPerson> guests;

  /// Whether the last save was refused because another device changed the meeting.
  bool changed = false;

  /// One request for as long as the form is open: a text corrected after a lost answer is still this meeting.
  final _intent = SameIntent();

  static List<MeMeetingPerson> _guestsOf(MeMeeting? m) =>
      [for (final g in m?.guests ?? const <MeMeetingPerson>[]) if (g.id.isNotEmpty) g];

  /// What the form says now.
  MeMeetingDraft draft() => MeMeetingDraft(
    requestId: _intent.idFor('meeting'),
    id: current?.id,
    revision: current?.revision,
    title: fields[_title].text,
    startsAt: when.start,
    endsAt: when.end,
    place: fields[_place].text,
    link: fields[_link].text,
    note: fields[_note].text,
    guests: [for (final g in guests) g.id],
  );

  /// Whether a meeting that stands keeps its times.
  bool get kept => current != null && when.start == start && when.end == end;

  /// What helps with the refusal shown: reading the meeting again, once another device changed it.
  FormRemedy? remedy(BuildContext at, MeMeetingCommands commands) => !changed
      ? null
      : (
          label: at.l10n.meMeetingReadAgain,
          key: const ValueKey('me-meeting-read-again'),
          run: () => _readAgain(at, commands),
        );

  /// Reads the meeting again into the form: null when it did, else why not.
  Future<String?> _readAgain(BuildContext at, MeMeetingCommands commands) async {
    final l10n = at.l10n, id = current?.id;
    if (id == null) {
      // A new meeting whose first answer was lost: the form does not know its id, so it closes, and the calendar, read
      // again by whoever opened the form, shows the meeting.
      TaskSession.maybeOf(at)?.completed();
      Navigator.of(at).pop(true);
      return null;
    }
    final (meeting: stands, :gone) = await commands.readAgain(id);
    changed = stands == null && !gone;
    if (!changed) readAgain?.call();
    if (stands != null) {
      _load(stands);
      return null;
    }
    return gone ? l10n.meMeetingGone : l10n.meMeetingActionFailed;
  }

  /// [m] replaces what was typed: the person makes their change once more.
  void _load(MeMeeting m) {
    current = m;
    start = wall(m.startsAt);
    end = wall(m.endsAt);
    when.set(start, end);
    fields[_title].text = m.title;
    fields[_place].text = m.place;
    fields[_link].text = m.link;
    fields[_note].text = m.note;
    guests = _guestsOf(m);
  }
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
    MeMeetingSaved.changedMeanwhile => l10n.meMeetingChangedMeanwhile,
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

  /// Takes the times of the meeting read again.
  void set(DateTime start, DateTime end) {
    day = DateTime(start.year, start.month, start.day);
    from = TimeOfDay.fromDateTime(start);
    endDay = DateTime(end.year, end.month, end.day);
    to = TimeOfDay.fromDateTime(end);
  }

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
    final format = personalFormatOf(context);
    String clock(TimeOfDay at) => format.timeOfDay(at.hour * 60 + at.minute);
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
              label: Text(l10n.meMeetingStartsAt(clock(when.from))),
              onPressed: () => pick(start: true),
            ),
            OutlinedButton.icon(
              key: const ValueKey('me-meeting-ends'),
              icon: const Icon(Icons.schedule_outlined),
              label: Text(l10n.meMeetingEndsAt(clock(when.to))),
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
