// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- a meeting from the person's calendar, as they may see it (me_meeting_v1): when and where, who organises
// it, and its guests (the organiser sees every guest's answer; a guest sees the others whose name they may see, the
// rest as a number). A guest accepts or declines it; its organiser changes it or calls it off.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/shortcuts/app_shortcuts.dart';
import '../../../core/shortcuts/shortcut_scope.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/async_read_body.dart';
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

class _MeMeetingSheet extends ConsumerWidget {
  const _MeMeetingSheet({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<MeMeeting>(
    value: ref.watch(meMeetingProvider(id)),
    onRetry: () => ref.invalidate(meMeetingProvider(id)),
    // a meeting no longer there for the person (called off and declined, a block): said so, not as a failure
    refusal: (error) => error is MeMeetingGone ? context.l10n.meMeetingGone : null,
    data: (m) => _MeetingBody(meeting: m),
  );
}

class _MeetingBody extends ConsumerWidget {
  const _MeetingBody({required this.meeting});

  final MeMeeting meeting;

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
    final m = meeting;
    final text = Theme.of(context).textTheme;
    final list = ListView(
      key: const ValueKey('me-meeting'),
      shrinkWrap: true,
      padding: AppSpacing.mdAll,
      children: [
        Text(m.title, style: text.titleLarge),
        if (m.cancelled)
          Text(l10n.meMeetingCancelled, key: const ValueKey('me-meeting-cancelled'),
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ListTile(
          leading: const Icon(Icons.schedule_outlined),
          title: Text(format.date(m.startsAt)),
          // #4805 -- an end on another day names that day
          subtitle: Text(
            l10n.meMeetingFromTo(
              format.time(m.startsAt),
              format.date(m.startsAt) == format.date(m.endsAt) ? format.time(m.endsAt) : '${format.date(m.endsAt)} ${format.time(m.endsAt)}',
            ),
          ),
        ),
        if (m.place.isNotEmpty) ListTile(leading: const Icon(Icons.place_outlined), title: Text(m.place)),
        if (m.link.isNotEmpty) ListTile(leading: const Icon(Icons.link), title: SelectableText(m.link)),
        if (m.note.isNotEmpty) ListTile(leading: const Icon(Icons.notes_outlined), title: Text(m.note)),
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: Text(m.mine ? l10n.meMeetingYouOrganise : l10n.meMeetingOrganisedBy(m.organiser)),
        ),
        Text(l10n.meMeetingGuests, style: text.titleSmall),
        for (final g in m.guests)
          ListTile(
            dense: true,
            title: Text(g.name),
            trailing: m.mine ? Text(_answerWord(l10n, g.answer)) : null,
          ),
        if (m.otherGuests > 0) ListTile(dense: true, title: Text(l10n.meMeetingOtherGuests(m.otherGuests))),
        // a meeting called off: its guest may still decline it, to take it out of their calendar
        if (!m.cancelled || !m.mine)
          Padding(padding: const EdgeInsets.only(top: AppSpacing.md), child: _actions(context, ref, l10n)),
      ],
    );
    if (m.mine) return list;
    // #4921 S8 -- an invitation's keys: E accepts it, X declines it
    return ShortcutScope(
      handlers: {
        if (_acceptable) AppShortcutId.doItem: () => _accept(context, ref),
        AppShortcutId.declineItem: () => _decline(context, ref),
      },
      child: Focus(autofocus: true, skipTraversal: true, child: list),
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

  Widget _actions(BuildContext context, WidgetRef ref, AppLocalizations l10n) => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.sm,
    children: m.mine
        ? [
            FilledButton.tonal(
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
            TextButton(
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

String _answerWord(AppLocalizations l10n, MeMeetingAnswer a) => switch (a) {
  MeMeetingAnswer.pending => l10n.meMeetingAnswerPending,
  MeMeetingAnswer.accepted => l10n.meMeetingAnswerAccepted,
  MeMeetingAnswer.declined => l10n.meMeetingAnswerDeclined,
  MeMeetingAnswer.unknown => '',
};
