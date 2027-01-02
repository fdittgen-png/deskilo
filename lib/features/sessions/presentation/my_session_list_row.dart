// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- one class of the person's own list, an entry of Me in the colour of its business: its day and hours on
// its business's wall clock (the zone named when it is not the device's), the class, who gives it, where and with whom it is
// booked, where it stands and until when it is cancelled free. An offered place is taken on its line; a tap opens the class
// in a sheet, where a booked place is cancelled and one waited for or offered is given up.
//
// An act goes to the host the row was read from, and what gives a place away asks first, naming the class, the business and
// the time. A refusal is said where it was asked, with Try again; a lost answer offers Send again (the same request, never
// a second booking). #4951 -- each act names its class to a screen reader and is keyed by its host and booking, so two
// rows of equal booking ids on two installations stay apart.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/business_icon.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/session_booking_commands.dart';
import '../domain/my_sessions.dart';
import '../domain/my_sessions_list.dart';
import '../domain/session_booking.dart' show SessionBookingState;
import '../providers/my_sessions_providers.dart';
import 'appointment_terms_lines.dart' show cancelTermsLines;
import 'roster_refusal_text.dart';
import 'session_leader_words.dart';

/// What a class of the person's says of itself at [now], on its business's clock.
class _Facts {
  _Facts(this.l10n, this.format, this.now, this.entry);

  /// Read for a build, which follows what changes in it.
  _Facts.watch(BuildContext context, WidgetRef ref, HostEntry<MySessionItem> entry)
    : this(context.l10n, ref.watch(appFormatProvider), ref.watch(nowOfProvider)(entry.item.workspaceId), entry);

  final AppLocalizations l10n;
  final AppFormat format;
  final DateTime now;
  final HostEntry<MySessionItem> entry;

  MySessionItem get item => entry.item;

  /// What the keys of its row end with.
  String get id => '${entry.source}-${item.id}';

  String _at(DateTime instant) => format.wallTime(entry.wall(instant));

  /// A moment, with its day where that is not today.
  String _until(DateTime instant) {
    final at = entry.wall(instant);
    final time = format.wallTime(at);
    return DateUtils.isSameDay(at, entry.wall(now)) ? time : '${format.dates(DateShape.weekdayMonthDay).format(at)} $time';
  }

  String get when =>
      '${format.dates(DateShape.weekdayDate).format(entry.day)}, ${_at(item.startsAt)}–${_at(item.endsAt)}';

  /// The same beside the column of its day: the weekday and the hours, the whole date where the year is another one.
  String get hours =>
      '${format.dates(entry.day.year == entry.wall(now).year ? DateShape.weekday : DateShape.weekdayDate).format(entry.day)}, '
      '${_at(item.startsAt)} – ${_at(item.endsAt)}';

  String get leaders => leaderNamesJoined(l10n, item.leaderNames);

  /// The class as a screen reader names it: what, when, where, who and with whom.
  String get spoken =>
      [item.serviceName, when, item.roomName, leaders, item.workspaceName].where((part) => part.isNotEmpty).join(', ');

  /// Where the person stands in it.
  String get stands => switch (item.state) {
    SessionBookingState.booked => l10n.meCommitmentBooked,
    SessionBookingState.held => l10n.sessionRosterStateHeld,
    SessionBookingState.waiting => switch (item.waitingPosition) {
      final int at when at > 0 => l10n.sessionBookingWaitingAt(at),
      _ => l10n.sessionBookingWaitingUnnumbered,
    },
    SessionBookingState.offered => l10n.meWaitingOfferedUntil(_until(item.offeredUntil ?? item.startsAt)),
    SessionBookingState.cancelled => l10n.myReservationsStatusCancelled,
    SessionBookingState.attended => l10n.mySessionsStateAttended,
    SessionBookingState.noShow => l10n.mySessionsStateMissed,
    SessionBookingState.unknown => l10n.mySessionsStateUnknown,
  };

  MeStanding get standing => switch (item.state) {
    SessionBookingState.cancelled => MeStanding.over,
    _ when !item.endsAt.isAfter(now) => MeStanding.past,
    SessionBookingState.attended || SessionBookingState.noShow => MeStanding.past,
    SessionBookingState.held || SessionBookingState.waiting || SessionBookingState.offered => MeStanding.waiting,
    SessionBookingState.booked || SessionBookingState.unknown => MeStanding.settled,
  };

  /// Until when it is cancelled free; null where that has passed or does not concern it.
  String? get cancelBy => switch (item.cancelDeadline) {
    final by? when item.state == SessionBookingState.booked && by.isAfter(now) => l10n.meCommitmentCancelBy(_until(by)),
    _ => null,
  };

  /// Whether a cancellation would come too late to be free.
  bool get late => item.cancelDeadline?.isBefore(now) ?? false;
}

/// Sends an act on a class to the host its row was read from. What did not get through stays in sight where it was asked.
mixin _Acting<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  HostEntry<MySessionItem> get entry;
  PersonalSource get host;
  bool get inCourse;
  VoidCallback get afterChange;

  bool busy = false;

  /// The act that did not get through, and how it ended.
  (MySessionAct, SessionCommandOutcome)? ended;

  Future<bool> _asks(MySessionAct act) async {
    if (act == MySessionAct.take) return true;
    final l10n = context.l10n;
    final facts = _Facts(l10n, ref.read(appFormatProvider), ref.read(nowOfProvider)(entry.item.workspaceId), entry), item = facts.item;
    // what an appointment's cancellation does to the money is read from its own host, which decides it
    final told = act == MySessionAct.cancel && item.appointment;
    final terms = told
        ? await ref.read(mySessionCommandsProvider(host)).cancelTerms(item.workspaceId, bookingId: item.id)
        : null;
    if (!mounted) return false;
    final late = act == MySessionAct.cancel && !inCourse && (terms?.late ?? facts.late);
    final question = act == MySessionAct.giveUp
        ? l10n.meWaitingGiveUpConfirm(item.serviceName, item.workspaceName, facts.when)
        : [if (late && !told) l10n.sessionBookingLateBody, '${item.serviceName} · ${item.workspaceName}', facts.when,
            if (told) ...cancelTermsLines(l10n, ref.read(appFormatProvider), terms),
            if (inCourse) l10n.courseEvening].join('\n');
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

  /// Whether [act] was done; it asks first unless the person was [asked] already.
  Future<bool> run(MySessionAct act, {bool asked = false}) async {
    if (busy || (!asked && !await _asks(act)) || !mounted) return false;
    final l10n = context.l10n, item = entry.item;
    // the class may have left the list when the answer comes
    final page = AppSnack.pageOf(context);
    setState(() => busy = true);
    final commands = ref.read(mySessionCommandsProvider(host));
    final outcome = await switch (act) {
      MySessionAct.take => commands.book(item.workspaceId, sessionId: item.sessionId, memberId: item.memberId!),
      MySessionAct.cancel || MySessionAct.giveUp => commands.cancel(item.workspaceId, bookingId: item.id),
    };
    final done = outcome is SessionCommandDone;
    if (mounted) {
      setState(() {
        busy = false;
        ended = done ? null : (act, outcome);
      });
    }
    if (!done) return false;
    if (page.mounted) {
      AppSnack.success(page, switch (act) {
        MySessionAct.take => l10n.meWaitingTaken(item.serviceName, item.workspaceName),
        MySessionAct.giveUp => l10n.meWaitingGivenUp(item.serviceName),
        MySessionAct.cancel => outcome.answer.late ? l10n.sessionBookingCancelledLate : l10n.sessionBookingCancelled,
      });
    }
    return true;
  }

  String endedWords(SessionCommandOutcome outcome) => switch (outcome) {
    SessionCommandLost() => context.l10n.sessionBookingLost,
    SessionCommandRefused(:final error) => rosterRefusalText(context, error) ?? context.l10n.sessionBookingFailed,
    SessionCommandDone() => context.l10n.sessionBookingFailed,
  };

  String againWords(SessionCommandOutcome outcome) =>
      outcome is SessionCommandLost ? context.l10n.sessionBookingSendAgain : context.l10n.commonRetry;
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

class _MySessionListRowState extends ConsumerState<MySessionListRow> with _Acting {
  @override
  HostEntry<MySessionItem> get entry => widget.entry;
  @override
  PersonalSource get host => widget.host;
  @override
  bool get inCourse => widget.inCourse;
  @override
  VoidCallback get afterChange => widget.afterChange;

  Future<void> _do(MySessionAct act, {bool asked = false}) async {
    if (await run(act, asked: asked)) afterChange();
  }

  Future<void> _open() => showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _SessionSheet(row: widget),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, facts = _Facts.watch(context, ref, entry), item = facts.item, id = facts.id;
    final cancelBy = inCourse ? null : facts.cancelBy;
    final (:from, :to) = meDayColumn(facts.format, entry.day);
    return MeEntry(
      key: ValueKey('my-session-card-$id'),
      title: item.serviceName,
      hue: MeTokens.of(context).sourceHueOf(item.workspaceId),
      standing: facts.standing,
      from: from,
      to: to,
      said: [facts.spoken, facts.stands, ?cancelBy].join(', '),
      lines: [
        Text(facts.hours, key: ValueKey('my-session-times-$id')),
        if (entry.foreignZone case final zone?) Text(l10n.myReservationsTimesIn(zone)),
        Text([facts.leaders, item.roomName, item.workspaceName].where((part) => part.isNotEmpty).join(' · ')),
        MeStandingWords(facts.stands, key: ValueKey('my-session-state-$id'), standing: facts.standing),
        if (cancelBy != null) Text(cancelBy, key: ValueKey('my-session-cancel-by-$id')),
        if (ended case (final act, final outcome))
          MeLineProblem(
            endedWords(outcome),
            key: ValueKey('my-session-failed-$id'),
            action: againWords(outcome),
            onAction: () => _do(act, asked: true),
          ),
      ],
      button: MySessionAct.of(item, facts.now).contains(MySessionAct.take)
          ? FilledButton.tonal(
              key: ValueKey('my-session-take-$id'),
              onPressed: busy ? null : () => _do(MySessionAct.take),
              child: Text(l10n.meWaitingTake, semanticsLabel: l10n.sessionActOn(l10n.meWaitingTake, facts.spoken)),
            )
          : null,
      onTap: _open,
    );
  }
}

/// One class of the person's, with what can be done about it.
class _SessionSheet extends ConsumerStatefulWidget {
  const _SessionSheet({required this.row});

  final MySessionListRow row;

  @override
  ConsumerState<_SessionSheet> createState() => _SessionSheetState();
}

class _SessionSheetState extends ConsumerState<_SessionSheet> with _Acting {
  @override
  HostEntry<MySessionItem> get entry => widget.row.entry;
  @override
  PersonalSource get host => widget.row.host;
  @override
  bool get inCourse => widget.row.inCourse;
  @override
  VoidCallback get afterChange => widget.row.afterChange;

  /// Does [act] and puts the sheet away: the list says where the person stands now.
  Future<void> _do(MySessionAct act, {bool asked = false}) async {
    if (!await run(act, asked: asked)) return;
    if (mounted) Navigator.of(context).pop();
    afterChange();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, facts = _Facts.watch(context, ref, entry), item = facts.item;
    final acts = MySessionAct.of(item, facts.now);
    return MeSheet(
      key: const ValueKey('my-session-sheet'),
      title: item.serviceName,
      face: MeFace.sign(Icons.event_available_outlined, hue: MeTokens.of(context).sourceHueOf(item.workspaceId)),
      closeKey: const ValueKey('my-session-sheet-close'),
      button: acts.isEmpty
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: MeSpace.s2,
              // what gives the person a place first
              children: [for (final act in acts.reversed) _button(l10n, act, facts)],
            ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: MeSpace.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MeFact(Icons.schedule, facts.when),
            if (entry.foreignZone case final zone?) MeFact(Icons.public, l10n.myReservationsTimesIn(zone)),
            if (facts.leaders.isNotEmpty) MeFact(Icons.person_outline, facts.leaders),
            if (item.roomName.isNotEmpty) MeFact(Icons.meeting_room_outlined, item.roomName),
            MeFact.faced(
              ref.watch(businessIconOfProvider)(
          id: item.workspaceId,
          name: item.workspaceName,
          installation: entry.source,
          size: MeFact.faceSize,
        ),
              item.workspaceName,
            ),
            MeFact(facts.standing.sign ?? Icons.event_available_outlined, facts.stands),
            if (facts.cancelBy case final by? when !inCourse) MeFact(Icons.undo_rounded, by),
            if (ended case (final act, final outcome))
              MeNotice(
                key: ValueKey('my-session-failed-${facts.id}'),
                icon: Icons.error_outline,
                text: endedWords(outcome),
                action: againWords(outcome),
                onAction: () => unawaited(_do(act, asked: true)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _button(AppLocalizations l10n, MySessionAct act, _Facts facts) {
    final word = _word(l10n, act), key = ValueKey('my-session-${act.name}-${facts.id}');
    final onPressed = busy ? null : () => unawaited(_do(act));
    // the short word on the button, the class it acts on for a screen reader
    final label = Text(word, semanticsLabel: l10n.sessionActOn(word, facts.spoken));
    return act == MySessionAct.take
        ? FilledButton(key: key, onPressed: onPressed, child: label)
        : OutlinedButton(key: key, onPressed: onPressed, child: label);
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
