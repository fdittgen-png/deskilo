// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- a meeting from the person's calendar, as they may see it (me_meeting_v1): when and where, who organises
// it, and its guests (the organiser sees every guest's answer; a guest sees the others whose name they may see, the
// rest as a number). A guest accepts or declines it; its organiser changes it or calls it off.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/shortcuts/app_shortcuts.dart';
import '../../../core/shortcuts/shortcut_scope.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/me_meeting_commands.dart';
import '../domain/me_meeting.dart';
import '../providers/me_calendar_providers.dart';
import 'me_meeting_form.dart';

/// Opens the meeting [id].
Future<void> showMeMeetingSheet(BuildContext context, String id) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _MeMeetingSheet(id: id),
);

const _sign = Icons.groups_outlined;
const _close = ValueKey('me-meeting-close');

class _MeMeetingSheet extends ConsumerWidget {
  const _MeMeetingSheet({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(meMeetingProvider(id)), known = read.hasError ? null : read.value;
    if (known != null) return _MeetingBody(meeting: known, reading: read.isLoading);
    return MeSheet(
      title: context.l10n.meCalendarKindMeeting,
      face: const MeFace.sign(_sign),
      closeKey: _close,
      child: AsyncReadBody<MeMeeting>(
        value: read,
        onRetry: () => ref.invalidate(meMeetingProvider(id)),
        // a meeting no longer there for the person (called off and declined, a block): said so, not as a failure
        refusal: (error) => error is MeMeetingGone ? context.l10n.meMeetingGone : null,
        data: (_) => const SizedBox.shrink(),
      ),
    );
  }
}

class _MeetingBody extends ConsumerWidget {
  const _MeetingBody({required this.meeting, required this.reading});

  final MeMeeting meeting;

  /// Whether it is read again after an act.
  final bool reading;

  /// Runs [action]; the meeting and the calendar are read again. Whether it was done.
  Future<bool> _do(BuildContext context, WidgetRef ref, String trace, Future<void> Function(MeMeetingCommands) action) async {
    final ok = await runGuarded(
      context,
      domain: 'me',
      message: trace,
      errorText: context.l10n.meMeetingActionFailed,
      action: () => action(ref.read(meMeetingCommandsProvider)),
    );
    if (!ok) return false;
    ref
      ..invalidate(meMeetingProvider(meeting.id))
      ..invalidate(meCalendarProvider);
    return true;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = personalFormatOf(context);
    final days = format.dates(DateShape.weekdayDate);
    final [day, last] = [for (final at in [m.startsAt, m.endsAt]) days.format(format.wall(at))];
    final sheet = MeSheet(
      key: const ValueKey('me-meeting'),
      title: m.title,
      face: const MeFace.sign(_sign),
      closeKey: _close,
      reading: reading,
      // a meeting called off: its guest may still decline it, to take it out of their calendar
      button: m.cancelled && m.mine ? null : _actions(context, ref, l10n),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: MeSpace.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (m.cancelled)
              MeNotice(
                key: const ValueKey('me-meeting-cancelled'),
                icon: Icons.block_rounded,
                text: l10n.meMeetingCancelled,
              ),
            MeFact(
              Icons.schedule,
              // #4805 -- an end on another day names that day
              '$day\n${l10n.meMeetingFromTo(format.time(m.startsAt), [if (last != day) last, format.time(m.endsAt)].join(' '))}',
            ),
            if (m.place.isNotEmpty) MeFact(Icons.place_outlined, m.place),
            if (m.link.isNotEmpty) MeFact(Icons.link, m.link, copies: true),
            if (m.note.isNotEmpty) MeFact(Icons.notes_outlined, m.note),
            MeFact(Icons.person_outline, m.mine ? l10n.meMeetingYouOrganise : l10n.meMeetingOrganisedBy(m.organiser)),
            MeHeading(l10n.meMeetingGuests),
            for (final g in m.guests)
              ListTile(
                leading: MeFace.person(g.name, size: MeSpace.s8),
                title: Text(g.name),
                subtitle: m.mine ? _Answer(g.answer) : null,
              ),
            if (m.otherGuests > 0)
              ListTile(
                leading: const MeFace.group(size: MeSpace.s8),
                title: Text(l10n.meMeetingOtherGuests(m.otherGuests)),
              ),
          ],
        ),
      ),
    );
    if (m.mine) return sheet;
    // #4921 S8 -- an invitation's keys: E accepts it, X declines it
    return ShortcutScope(
      handlers: {
        if (_acceptable) AppShortcutId.doItem: () => _accept(context, ref),
        AppShortcutId.declineItem: () => _decline(context, ref),
      },
      child: Focus(autofocus: true, skipTraversal: true, child: sheet),
    );
  }

  /// Whether the guest may accept it now: not called off, not accepted yet.
  bool get _acceptable => !m.cancelled && m.answer != MeMeetingAnswer.accepted;

  void _accept(BuildContext context, WidgetRef ref) =>
      unawaited(_do(context, ref, 'meeting accept failed', (c) => c.accept(meeting.id)));

  Future<void> _decline(BuildContext context, WidgetRef ref) async {
    final done = await _do(context, ref, 'meeting decline failed', (c) => c.decline(meeting.id));
    // a meeting declined leaves the person's calendar
    if (done && context.mounted) Navigator.of(context).pop();
  }

  Widget _actions(BuildContext context, WidgetRef ref, AppLocalizations l10n) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: MeSpace.s2,
    children: m.mine
        ? [
            FilledButton(
              key: const ValueKey('me-meeting-change'),
              onPressed: () async {
                final set = await showMeMeetingForm(
                  context,
                  ref.read(meMeetingCommandsProvider),
                  now: ref.read(clockProvider).now,
                  meeting: meeting,
                );
                if (set) {
                  ref
                    ..invalidate(meMeetingProvider(meeting.id))
                    ..invalidate(meCalendarProvider);
                }
              },
              child: Text(l10n.meMeetingChange),
            ),
            OutlinedButton(
              key: const ValueKey('me-meeting-call-off'),
              onPressed: () async {
                final sure = await showAppDialog<bool>(
                  context: context,
                  builder: (dialog) => AlertDialog(
                    content: Text(l10n.meMeetingCallOffQuestion),
                    actions: [
                      TextButton(
                        key: const ValueKey('me-meeting-call-off-keep'),
                        onPressed: () => Navigator.of(dialog).pop(false),
                        child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
                      ),
                      FilledButton(
                        key: const ValueKey('me-meeting-call-off-sure'),
                        onPressed: () => Navigator.of(dialog).pop(true),
                        child: Text(l10n.meMeetingCallOff),
                      ),
                    ],
                  ),
                );
                if ((sure ?? false) && context.mounted) {
                  await _do(context, ref, 'meeting cancel failed', (c) => c.cancel(meeting.id));
                }
              },
              child: Text(l10n.meMeetingCallOff),
            ),
          ]
        : [
            if (!m.cancelled)
              FilledButton(
                key: const ValueKey('me-meeting-accept'),
                onPressed: _acceptable ? () => _accept(context, ref) : null,
                child: Text(l10n.meMeetingAccept),
              ),
            OutlinedButton(
              key: const ValueKey('me-meeting-decline'),
              onPressed: () => unawaited(_decline(context, ref)),
              child: Text(l10n.meMeetingDecline),
            ),
          ],
  );

  MeMeeting get m => meeting;
}

/// What a guest answered, as its organiser reads it.
class _Answer extends StatelessWidget {
  const _Answer(this.answer);

  final MeMeetingAnswer answer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return switch (answer) {
      MeMeetingAnswer.pending => MeStandingWords(l10n.meMeetingAnswerPending, standing: MeStanding.waiting),
      MeMeetingAnswer.accepted => MeStandingWords(l10n.meMeetingAnswerAccepted, standing: MeStanding.here),
      MeMeetingAnswer.declined => MeStandingWords(l10n.meMeetingAnswerDeclined, standing: MeStanding.over),
      // a word of a later version: said by nobody rather than guessed
      MeMeetingAnswer.unknown => const SizedBox.shrink(),
    };
  }
}
