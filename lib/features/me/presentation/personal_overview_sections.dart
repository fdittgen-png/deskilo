// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › Today: the next thing the person has to turn up for, and the frame every section of the page shares. Each source has
// its own state: a read in progress, a failure with its own Try again, a host that did not answer said beside what the
// others answered. A successful empty answer is said for what it covers, never as "nothing at all".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart' show TileShape, WordsAndButton;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/failure/problem_report.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/time_zones.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/me_kit/me_business_date.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../sessions/presentation/session_leader_words.dart';
import '../application/personal_commitments.dart';
import '../application/personal_overview.dart';
import '../domain/personal_commitment.dart';
import 'commitment_words.dart';
import 'me_calendar_entry.dart' show MeCalendarEntry;
import 'me_data_tab.dart';
import 'personal_waiting_places.dart';

/// One section of Today: its heading, with the way to all of it at the end of the line, and its things.
class OverviewSection extends StatelessWidget {
  const OverviewSection({
    super.key,
    required this.sectionKey,
    required this.title,
    required this.children,
    this.now = false,
    this.end,
  });

  final String sectionKey;
  final String title;

  /// Whether it is what the page leads with.
  final bool now;
  final Widget? end;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    key: ValueKey(sectionKey),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MeHeading(title, now: now, end: end),
      ...children,
    ],
  );
}

/// What a section says in words of its own, in line with its entries.
class OverviewWords extends StatelessWidget {
  const OverviewWords({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s2),
    child: child,
  );
}

/// A source that is still being read.
class SectionLoading extends StatelessWidget {
  const SectionLoading({super.key});

  @override
  Widget build(BuildContext context) => const OverviewWords(child: LinearProgressIndicator());
}

/// A source that could not be read, with its own way to ask again.
class SourceUnavailable extends StatelessWidget {
  const SourceUnavailable({
    super.key,
    required this.text,
    required this.onRetry,
  });

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => MeNotice(
    text: text,
    action: context.l10n.commonRetry,
    onAction: onRetry,
  );
}

/// The earliest own booking still to come, across every workspace host my
/// account names, in the window My reservations starts with.
class NextCommitmentSection extends ConsumerWidget {
  const NextCommitmentSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final window = ref.watch(myReservationsWindowControllerProvider);
    final value = window.value;
    return OverviewSection(
      sectionKey: 'me-overview-next',
      title: l10n.meOverviewNextTitle,
      now: true,
      children: [
        if (value != null)
          _NextBody(window: value)
        // #4414 kept: the overview names the source that failed, Try again
        else if (window.hasError)
          SourceUnavailable(
            key: const ValueKey('me-overview-next-unavailable'),
            text: l10n.meOverviewNextUnavailable,
            // The limits are read again too: a failed read of them is
            // what most often leaves the window without a value.
            onRetry: () => ref
              ..invalidate(myReservationsLimitsProvider)
              ..invalidate(myReservationsWindowControllerProvider),
          )
        else
          const SectionLoading(key: ValueKey('me-overview-next-loading')),
      ],
    );
  }
}

class _NextBody extends ConsumerWidget {
  const _NextBody({required this.window});

  final MyReservationsWindow window;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final query = MyReservationsQuery(from: window.from, to: window.to);
    final composed = ref.watch(myReservationsComposerProvider(query));
    final composition = composed.value;
    if (composition == null) {
      // #4414 kept: the overview names the source that failed, Try again
      return composed.hasError
          ? SourceUnavailable(
              key: const ValueKey('me-overview-next-unavailable'),
              text: l10n.meOverviewNextUnavailable,
              onRetry: () =>
                  ref.invalidate(myReservationsComposerProvider(query)),
            )
          : const SectionLoading(key: ValueKey('me-overview-next-loading'));
    }
    // #3634 -- the classes the person holds a place in, from the same hosts and window.
    final sessions = ref.watch(shownMySessionsProvider(query)), nowOf = ref.watch(nowOfProvider);
    final next = nextCommitmentOf(composition, ref.watch(realClockProvider).now(), sessions: sessions, nowOf: nowOf);
    final format = ref.watch(personalFormatProvider);
    final composer = ref.read(myReservationsComposerProvider(query).notifier);
    final commitment = next.commitment;
    // A place booking is checked in through its composer; #3635 -- a class on the host it was read from, as the
    // person's own check-in. Null when checked in, else the sentence that says why not.
    Future<String?> checkIn(PersonalCommitment c) async {
      if (!c.ofSession) {
        try {
          await composer.checkIn(c.source, c.id);
          return null;
        } on Object catch (e, st) {
          // The host's refusal in words; My reservations keeps it beside the booking.
          TraceLogger.instance.log(TraceLevel.info, 'me', 'a place check-in was refused', error: e, stackTrace: st);
          return guardedFailureText(l10n, e, otherwise: causeUnknown(l10n, l10n.myReservationsActionFailed));
        }
      }
      final host = sessions?.slotOf(c.source)?.source;
      if (host == null) return causeUnknown(l10n, l10n.myReservationsActionFailed);
      final outcome = await ref.read(mySessionCommandsProvider(host)).checkIn(c.businessId, bookingId: c.id);
      if (outcome is! SessionCommandLost && context.mounted) ref.invalidate(mySessionsComposerProvider(query));
      return _sessionCheckInWords(l10n, outcome);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final slot in next.failed)
          SourceUnavailable(
            key: ValueKey('me-overview-next-failed-${slot.sourceId}'),
            text: l10n.meOverviewNextHostFailed(
              slot.labels.isEmpty
                  ? l10n.meSourceUnnamed
                  : slot.labels.toSet().join(', '),
            ),
            onRetry: () {
              composer.retry(slot.sourceId);
              ref.read(mySessionsComposerProvider(query).notifier).retry(slot.sourceId);
            },
          ),
        if (next.reading)
          const SectionLoading(key: ValueKey('me-overview-next-loading'))
        else if (commitment != null)
          // the next one, and below it each other class that can be checked in to now
          for (final c in [commitment, ...next.alsoOpen])
            _Commitment(
              commitment: c,
              format: format,
              checkIn: checkIn,
              now: nowOf(c.businessId),
              dateThere: businessDateWords(ref, l10n, format, c.businessId),
              leads: identical(c, commitment),
            )
        else if (next.complete)
          const _NothingBooked(key: ValueKey('me-overview-next-none'))
        else if (next.failed.isEmpty)
          OverviewWords(
            child: Text(
              l10n.meOverviewNextNotYet,
              key: const ValueKey('me-overview-next-not-yet'),
            ),
          ),
        // #3634 -- the places waited for or offered: their own rows, never the commitment above.
        PersonalWaitingPlaces(
          places: waitingPlacesOf(sessions, ref.watch(realClockProvider).now(), nowOf: nowOf),
          format: format,
          afterChange: () => ref.invalidate(mySessionsComposerProvider(query)),
        ),
      ],
    );
  }
}

/// One commitment, drawn as the calendar draws it, in the colour of its business: its hours in the business's own zone
/// (named when it is not the person's), what and where, and what can be done about it now.
class _Commitment extends StatelessWidget {
  const _Commitment({
    required this.commitment,
    required this.format,
    required this.checkIn,
    required this.now,
    this.dateThere,
    this.leads = true,
  });

  /// Whether it is the next one; false for a class of the same hour below it.
  final bool leads;
  final PersonalCommitment commitment;
  final AppFormat format;
  final DateTime now;

  /// The chosen date of its business in words; null in real time.
  final String? dateThere;
  final Future<String?> Function(PersonalCommitment c) checkIn;

  @override
  Widget build(BuildContext context) {
    final c = commitment, hue = MeTokens.of(context).sourceHueOf(c.businessId);
    return Padding(
      key: ValueKey('me-overview-next-${c.source}-${c.id}'),
      padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2),
      child: TileShape(
        color: hue,
        child: WordsAndButton(
          words: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(MeSpace.s5, MeSpace.s4, MeSpace.s4, MeSpace.s4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MeFace.sign(commitmentIcon(c), hue: hue),
                const SizedBox(width: MeSpace.s4),
                Expanded(child: _words(context)),
              ],
            ),
          ),
          button: Padding(
            padding: const EdgeInsetsDirectional.only(start: MeSpace.s4, end: MeSpace.s4, bottom: MeSpace.s2),
            child: Wrap(
              spacing: MeSpace.s2,
              runSpacing: MeSpace.s2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _NextAction(commitment: c, checkIn: checkIn, id: leads ? '' : '-${c.id}'),
                // the booking itself, beside the action where that is not already it
                if (c.canCheckIn)
                  TextButton(
                    key: ValueKey('me-overview-next-details${leads ? '' : '-${c.id}'}'),
                    onPressed: () => context.go(_detailsOf(c)),
                    child: Text(context.l10n.bookingOpenDetails),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _words(BuildContext context) {
    final l10n = context.l10n, text = Theme.of(context).textTheme, t = MeTokens.of(context);
    final c = commitment, zone = c.zone, known = zone != null && TimeZones.isKnown(zone);
    DateTime wall(DateTime instant) => known
        ? tz.TZDateTime.from(instant, tz.getLocation(zone))
        : personalFormatOf(context).wall(instant);
    final start = wall(c.startsAt), end = wall(c.endsAt);
    final elsewhere = known && start.timeZoneOffset != personalFormatOf(context).wall(c.startsAt).timeZoneOffset;
    String dayOf(DateTime at) => format.dates(DateShape.weekdayMonthDay).format(at);
    // within the hour before it starts, how soon
    final until = c.startsAt.difference(now).inMinutes;
    final soon = c.state == CommitmentState.upcoming && until >= 0 && until < 60 ? until : null;
    final quiet = text.bodySmall?.copyWith(color: t.secondaryText);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          c.label.isEmpty ? l10n.myReservationsUnnamedPlace : c.label,
          style: text.headlineSmall?.copyWith(color: t.text).meDisplay,
        ),
        if (soon != null)
          Text(
            l10n.meUpNextIn(soon),
            key: ValueKey('me-overview-next-soon-${c.id}'),
            style: text.labelLarge?.copyWith(color: t.accent).meSelected,
          ),
        Text(
          '${dayOf(start)} · ${format.wallTime(start)}–${format.wallTime(end)}',
          style: text.bodyLarge?.copyWith(color: t.text),
        ),
        const SizedBox(height: MeSpace.hair),
        Text(
          [
            commitmentKindWords(l10n, c),
            leaderNamesJoined(l10n, c.leaderNames),
            c.businessName,
            ?dateThere,
          ].where((words) => words.isNotEmpty).join(' · '),
          style: quiet,
        ),
        if (elsewhere) Text(l10n.meOverviewNextZone(zone), style: quiet),
        // until when it is given back without losing what paid it, on the business's clock
        if (c.cancelDeadline case final by? when c.state == CommitmentState.upcoming)
          Text(
            l10n.meCommitmentCancelBy('${dayOf(wall(by))} ${format.wallTime(wall(by))}'),
            key: ValueKey('me-overview-next-cancel-by-${c.id}'),
            style: quiet,
          ),
        const SizedBox(height: MeSpace.s1),
        _State(commitment: c),
      ],
    );
  }
}

/// Where a commitment stands: quiet while it is to come, a tick beside the words once the person is there.
class _State extends StatelessWidget {
  const _State({required this.commitment});

  final PersonalCommitment commitment;

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle.merge(
      style: Theme.of(context).textTheme.bodySmall,
      child: MeStandingWords(
        commitmentStateWords(context.l10n, commitment.state, kind: commitment.kind),
        standing: commitment.state == CommitmentState.ongoing ? MeStanding.here : MeStanding.settled,
      ),
    );
  }
}

/// The one filled action of Next up: "Check in" while the window is open
/// (and it checks in), else "Details" (the booking, in My reservations).
class _NextAction extends StatefulWidget {
  const _NextAction({required this.commitment, required this.checkIn, required this.id});

  /// What the key of the button ends with, so that each of several is found.
  final String id;
  final PersonalCommitment commitment;
  final Future<String?> Function(PersonalCommitment c) checkIn;

  @override
  State<_NextAction> createState() => _NextActionState();
}

class _NextActionState extends State<_NextAction> {
  bool _busy = false;

  Future<void> _checkIn() async {
    final page = AppSnack.pageOf(context);
    final l10n = context.l10n;
    setState(() => _busy = true);
    final refused = await widget.checkIn(widget.commitment);
    if (page.mounted) {
      refused == null
          ? AppSnack.success(page, l10n.myReservationsCheckInDone)
          : AppSnack.error(page, refused);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // #3635 -- a class is checked in from here too, while its host opens the check-in.
    final open = widget.commitment.canCheckIn;
    return FilledButton(
      key: ValueKey('me-overview-next-action${widget.id}'),
      onPressed: _busy
          ? null
          : open
              ? _checkIn
              : () => context.go(_detailsOf(widget.commitment)),
      child: Text(open ? l10n.myReservationsCheckIn : l10n.bookingOpenDetails),
    );
  }
}

/// Where a commitment's details are: a class's in the person's calendar, a place booking's in My reservations.
String _detailsOf(PersonalCommitment c) =>
    c.ofSession ? MeCalendarEntry.path : meDataRoute(view: MeDataView.reservations);

/// #3635 -- the sentence a person's check-in to their own class ends with: null when checked in; a refusal in the
/// sessions' words; an answer that never came said as safe to send again (the same request is resent).
String? _sessionCheckInWords(AppLocalizations l10n, SessionCommandOutcome outcome) => switch (outcome) {
  SessionCommandDone() => null,
  SessionCommandRefused(:final error) => knownRefusalText(l10n, error) ?? causeUnknown(l10n, l10n.myReservationsActionFailed),
  SessionCommandLost() => l10n.sessionRosterLost,
};

/// Nothing booked in the window: one quiet sentence and the one filled
/// action, which opens the places to book in (the Places tab; its rows
/// book one space each).
class _NothingBooked extends StatelessWidget {
  const _NothingBooked({super.key});

  @override
  Widget build(BuildContext context) => WordsAndButton(
    words: OverviewWords(child: Text(context.l10n.meNextNothingWeek)),
    button: OverviewWords(
      child: FilledButton(
        key: const ValueKey('me-overview-next-book'),
        onPressed: () => context.go(Routes.meSpaces),
        child: Text(context.l10n.meNextBook),
      ),
    ),
  );
}
