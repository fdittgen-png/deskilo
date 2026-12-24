// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- one class of the person's own list: its day and hours on its business's wall clock (the zone
// named when it is not the device's), the class, who gives it, where and with whom it is booked, where it stands and
// until when it is cancelled free. Its acts -- cancel a booked place, give up a place waited for or offered, take an
// offered place -- go to the host the row was read from, each after a question that names the class, the business
// and the time. A refusal is said on the row with Try again; a lost answer offers Send again (the same request, never
// a second booking). #4951 -- each act names its class to a screen reader and is keyed by its host and booking, so two
// rows of equal booking ids on two installations stay apart.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/session_booking_commands.dart';
import '../domain/my_sessions.dart';
import '../domain/my_sessions_list.dart';
import '../domain/session_booking.dart' show SessionBookingState;
import '../providers/my_sessions_providers.dart';
import 'roster_refusal_text.dart';
import 'session_leader_words.dart';

/// Where the person stands in the class of [item].
String _stateWords(AppLocalizations l10n, AppFormat format, HostEntry<MySessionItem> entry) {
  final item = entry.item;
  return switch (item.state) {
    SessionBookingState.booked => l10n.meCommitmentBooked,
    SessionBookingState.held => l10n.sessionRosterStateHeld,
    SessionBookingState.waiting => switch (item.waitingPosition) {
      final int at when at > 0 => l10n.sessionBookingWaitingAt(at),
      _ => l10n.sessionBookingWaitingUnnumbered,
    },
    SessionBookingState.offered => l10n.meWaitingOfferedUntil(
      format.wallTime(entry.wall(item.offeredUntil ?? item.startsAt)),
    ),
    SessionBookingState.cancelled => l10n.myReservationsStatusCancelled,
    SessionBookingState.attended => l10n.mySessionsStateAttended,
    SessionBookingState.noShow => l10n.mySessionsStateMissed,
    SessionBookingState.unknown => l10n.mySessionsStateUnknown,
  };
}

class MySessionListRow extends ConsumerStatefulWidget {
  const MySessionListRow({super.key, required this.entry, required this.host, required this.afterChange, this.inCourse = false});

  final HostEntry<MySessionItem> entry;

  /// The host the row was read from: its acts go there.
  final PersonalSource host;

  /// The class is one date of a course the person is in: giving it up changes no amount and is never late.
  final bool inCourse;

  /// Called once an act was done, so the classes are read again.
  final VoidCallback afterChange;

  @override
  ConsumerState<MySessionListRow> createState() => _MySessionListRowState();
}

class _MySessionListRowState extends ConsumerState<MySessionListRow> {
  MySessionAct? _busy;
  MySessionAct? _failed;
  SessionCommandOutcome? _outcome;

  MySessionItem get _item => widget.entry.item;

  AppFormat get _format => ref.read(appFormatProvider);

  String get _when {
    final e = widget.entry;
    return '${_format.dates(DateShape.weekdayDate).format(e.day)}, '
        '${_format.wallTime(e.wall(_item.startsAt))}–${_format.wallTime(e.wall(_item.endsAt))}';
  }

  /// The class as a screen reader names it: what, when, where, who and with whom.
  String get _spoken => [
    _item.serviceName,
    _when,
    _item.roomName,
    leaderNamesJoined(context.l10n, _item.leaderNames),
    _item.workspaceName,
  ].where((part) => part.isNotEmpty).join(', ');

  bool get _late {
    final deadline = _item.cancelDeadline;
    return deadline != null && ref.read(clockProvider).now().isAfter(deadline);
  }

  Future<bool> _ask(MySessionAct act) async {
    if (act == MySessionAct.take) return true;
    final l10n = context.l10n;
    final late = act == MySessionAct.cancel && !widget.inCourse && _late;
    final question = act == MySessionAct.giveUp
        ? l10n.meWaitingGiveUpConfirm(_item.serviceName, _item.workspaceName, _when)
        : [if (late) l10n.sessionBookingLateBody, '${_item.serviceName} · ${_item.workspaceName}', _when,
            if (widget.inCourse) l10n.courseEvening].join('\n');
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (_) => MySessionQuestion(
        title: act == MySessionAct.cancel ? (late ? l10n.sessionBookingLateTitle : l10n.sessionBookingCancel) : null,
        question: question,
        confirm: _word(l10n, act),
      ),
    );
    return agreed ?? false;
  }

  Future<void> _act(MySessionAct act, {bool asked = false}) async {
    if (_busy != null || (!asked && !await _ask(act)) || !mounted) return;
    final l10n = context.l10n;
    final item = _item;
    setState(() => _busy = act);
    final commands = ref.read(mySessionCommandsProvider(widget.host));
    final outcome = await switch (act) {
      MySessionAct.take => commands.book(item.workspaceId, sessionId: item.sessionId, memberId: item.memberId!),
      MySessionAct.cancel || MySessionAct.giveUp => commands.cancel(item.workspaceId, bookingId: item.id),
    };
    if (outcome is SessionCommandDone) {
      final done = switch (act) {
        MySessionAct.take => l10n.meWaitingTaken(item.serviceName, item.workspaceName),
        MySessionAct.giveUp => l10n.meWaitingGivenUp(item.serviceName),
        MySessionAct.cancel => outcome.answer.late ? l10n.sessionBookingCancelledLate : l10n.sessionBookingCancelled,
      };
      if (mounted) {
        AppSnack.success(context, done);
        setState(() => _busy = _failed = _outcome = null);
      }
      widget.afterChange();
      return;
    }
    if (mounted) {
      setState(() {
        _busy = null;
        _failed = act;
        _outcome = outcome;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = ref.watch(appFormatProvider);
    final now = ref.watch(clockProvider).now();
    final e = widget.entry;
    final item = e.item;
    final key = '${e.source}-${item.id}';
    final zone = e.foreignZone;
    final deadline = item.cancelDeadline;
    final failed = _failed;
    final outcome = _outcome;
    return Card(
      key: ValueKey('my-session-card-$key'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: AppSpacing.smAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_when, key: ValueKey('my-session-times-$key'), style: theme.textTheme.bodyLarge),
            if (zone != null) Text(l10n.myReservationsTimesIn(zone), style: theme.textTheme.bodySmall),
            const SizedBox(height: AppSpacing.xs),
            Row(children: [
              const Icon(Icons.event_available_outlined),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(item.serviceName, style: theme.textTheme.titleMedium)),
              Flexible(
                child: Text(
                  _stateWords(l10n, format, e),
                  key: ValueKey('my-session-state-$key'),
                  style: theme.textTheme.labelLarge,
                  textAlign: TextAlign.end,
                ),
              ),
            ]),
            Text(
              [leaderNamesJoined(l10n, item.leaderNames), item.roomName, item.workspaceName].where((p) => p.isNotEmpty).join(' · '),
              style: theme.textTheme.bodySmall,
            ),
            if (!widget.inCourse && item.state == SessionBookingState.booked && deadline != null && deadline.isAfter(now))
              Text(
                l10n.meCommitmentCancelBy(format.wallTime(e.wall(deadline))),
                key: ValueKey('my-session-cancel-by-$key'),
                style: theme.textTheme.bodySmall,
              ),
            if (failed != null && outcome != null) ...[
              const SizedBox(height: AppSpacing.sm),
              InlineBanner(
                key: ValueKey('my-session-failed-$key'),
                icon: Icons.error_outline,
                text: switch (outcome) {
                  SessionCommandLost() => l10n.sessionBookingLost,
                  SessionCommandRefused(:final error) => rosterRefusalText(context, error) ?? l10n.sessionBookingFailed,
                  SessionCommandDone() => l10n.sessionBookingFailed,
                },
                actionLabel: outcome is SessionCommandLost ? l10n.sessionBookingSendAgain : l10n.commonRetry,
                onAction: () => _act(failed, asked: true),
              ),
            ],
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final act in MySessionAct.of(item, now))
                  _button(l10n, act, key: key, onPressed: _busy == null ? () => _act(act) : null),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _button(AppLocalizations l10n, MySessionAct act, {required String key, required VoidCallback? onPressed}) {
    final word = _word(l10n, act);
    // the short word on the button, the class it acts on for a screen reader
    final label = Text(word, semanticsLabel: l10n.sessionActOn(word, _spoken));
    return act == MySessionAct.take
        ? FilledButton(key: ValueKey('my-session-${act.name}-$key'), onPressed: onPressed, child: label)
        : TextButton(key: ValueKey('my-session-${act.name}-$key'), onPressed: onPressed, child: label);
  }
}

String _word(AppLocalizations l10n, MySessionAct act) => switch (act) {
  MySessionAct.cancel => l10n.sessionBookingCancel,
  MySessionAct.giveUp => l10n.meWaitingGiveUp,
  MySessionAct.take => l10n.meWaitingTake,
};

/// The question an act on a class asks before anything changes: [question] names the class, the business and the time;
/// Keep my place answers false, [confirm] true.
@visibleForTesting
class MySessionQuestion extends StatelessWidget {
  const MySessionQuestion({super.key, required this.title, required this.question, required this.confirm});

  final String? title;
  final String question;
  final String confirm;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: title == null ? null : Text(title!),
    content: Text(question, key: const ValueKey('my-session-question')),
    actions: [
      TextButton(
        key: const ValueKey('my-session-keep'),
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(context.l10n.sessionBookingKeep),
      ),
      FilledButton(
        key: const ValueKey('my-session-confirm'),
        onPressed: () => Navigator.of(context).pop(true),
        child: Text(confirm),
      ),
    ],
  );
}
