// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2554 C2 — the Overview's Next commitment section, and the frame every
// section shares. Each source has its own state: a read in progress, a
// failure with its own Try again, a host that did not answer said beside
// what the others answered. A successful empty answer is said for what it
// covers, never as "nothing at all".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/time_zones.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/personal_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/kit/retry_notice.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../application/personal_commitments.dart';
import '../application/personal_overview.dart';
import '../domain/personal_commitment.dart';
import 'commitment_words.dart';
import 'kit/me_tokens.dart';
import 'me_calendar_entry.dart' show MeCalendarEntry;
import 'me_data_tab.dart';
import 'personal_waiting_places.dart';

/// One section of the Overview: a titled surface, never a button itself. #4921 -- a Me card: soft elevation, no
/// hairline in the light scheme; [hero] is the tinted card that leads the page (Up next).
class OverviewSection extends StatelessWidget {
  const OverviewSection({
    super.key,
    required this.sectionKey,
    required this.title,
    required this.expanded,
    required this.children,
    this.hero = false,
  });

  final String sectionKey;
  final String title;
  final bool expanded;
  final List<Widget> children;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final tokens = PersonalTheme.of(context);
    final me = MeTokens.of(context);
    final theme = Theme.of(context);
    return Container(
      key: ValueKey(sectionKey),
      width: double.infinity,
      padding: EdgeInsets.all(expanded ? AppSpacing.xl : AppSpacing.lg),
      decoration: BoxDecoration(
        color: hero ? me.accentTint : me.surface,
        borderRadius: hero ? MeRadius.panelAll : MeRadius.cardAll,
        boxShadow: hero ? null : MeElevation.e1(me),
        border: me.isDark && !hero ? Border.all(color: me.decorativeBorder) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: hero
                  ? theme.textTheme.labelLarge?.copyWith(color: me.accent, fontWeight: FontWeight.w800)
                  : theme.textTheme.titleLarge?.copyWith(color: tokens.text, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ...children,
        ],
      ),
    );
  }
}

/// A source that is still being read.
class SectionLoading extends StatelessWidget {
  const SectionLoading({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: LinearProgressIndicator(),
  );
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: RetryNotice(
      text: text,
      retryLabel: context.l10n.commonRetry,
      onRetry: onRetry,
    ),
  );
}

/// The earliest own booking still to come, across every workspace host my
/// account names, in the window My reservations starts with.
class NextCommitmentSection extends ConsumerWidget {
  const NextCommitmentSection({super.key, required this.expanded});

  final bool expanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final window = ref.watch(myReservationsWindowControllerProvider);
    final value = window.value;
    return OverviewSection(
      sectionKey: 'me-overview-next',
      title: l10n.meOverviewNextTitle,
      expanded: expanded,
      hero: true,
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
    final sessions = ref.watch(mySessionsComposerProvider(query)).value;
    final next = nextCommitmentOf(composition, ref.watch(clockProvider).now(), sessions: sessions);
    final format = ref.watch(personalFormatProvider);
    final composer = ref.read(myReservationsComposerProvider(query).notifier);
    final commitment = next.commitment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final slot in next.failed)
          SourceUnavailable(
            key: ValueKey('me-overview-next-failed-${slot.sourceId}'),
            text: l10n.meOverviewNextHostFailed(
              slot.labels.isEmpty
                  ? l10n.meSourceUnnamed
                  : slot.labels.join(', '),
            ),
            onRetry: () {
              composer.retry(slot.sourceId);
              ref.read(mySessionsComposerProvider(query).notifier).retry(slot.sourceId);
            },
          ),
        if (next.reading)
          const SectionLoading(key: ValueKey('me-overview-next-loading'))
        else if (commitment != null)
          _Commitment(
            commitment: commitment,
            format: format,
            checkIn: composer.checkIn,
            now: ref.watch(clockProvider).now(),
          )
        else if (next.complete)
          const _NothingBooked(key: ValueKey('me-overview-next-none'))
        else if (next.failed.isEmpty)
          Text(
            l10n.meOverviewNextNotYet,
            key: const ValueKey('me-overview-next-not-yet'),
          ),
        // #3634 -- the places waited for or offered: their own rows, never the commitment above.
        PersonalWaitingPlaces(
          places: waitingPlacesOf(sessions, ref.watch(clockProvider).now()),
          format: format,
          afterChange: () => ref.invalidate(mySessionsComposerProvider(query)),
        ),
      ],
    );
  }
}

/// One commitment: what and where, its day and hours in its business's own
/// zone (named when it is not the device's), and where it stands.
class _Commitment extends StatelessWidget {
  const _Commitment({
    required this.commitment,
    required this.format,
    required this.checkIn,
    required this.now,
  });

  final PersonalCommitment commitment;
  final AppFormat format;
  final DateTime now;
  final Future<void> Function(String source, String id) checkIn;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final tokens = PersonalTheme.of(context);
    final c = commitment;
    final zone = c.zone;
    final known = zone != null && TimeZones.isKnown(zone);
    DateTime wall(DateTime instant) => known
        ? tz.TZDateTime.from(instant, tz.getLocation(zone))
        : personalFormatOf(context).wall(instant);
    final start = wall(c.startsAt);
    final end = wall(c.endsAt);
    final showZone =
        known && start.timeZoneOffset != personalFormatOf(context).wall(c.startsAt).timeZoneOffset;
    final place = c.label.isEmpty ? l10n.myReservationsUnnamedPlace : c.label;
    final day = format.dates(DateShape.weekdayMonthDay).format(start);
    final secondary = theme.textTheme.bodySmall?.copyWith(
      color: tokens.secondaryText,
    );
    final kind = commitmentKindWords(l10n, c);
    // #4921 -- within the hour before it starts, how soon.
    final until = c.startsAt.difference(now).inMinutes;
    final soon = c.state == CommitmentState.upcoming && until >= 0 && until < 60 ? until : null;
    return Column(
      key: ValueKey('me-overview-next-${c.source}-${c.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(commitmentIcon(c), color: tokens.primary),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                place,
                style: (theme.textTheme.headlineSmall ?? theme.textTheme.titleMedium)
                    ?.copyWith(fontWeight: FontWeight.w800, color: tokens.text),
              ),
            ),
            // Flexible: at twice the text on a narrow phone the state word
            // gives way instead of pushing the row past the edge (#4022).
            Flexible(
              child: StatusChip(
                tone: c.state == CommitmentState.ongoing
                    ? StatusTone.ok
                    : StatusTone.neutral,
                label: commitmentStateWords(l10n, c.state, kind: c.kind),
              ),
            ),
          ],
        ),
        if (soon case final minutes?)
          Text(
            context.l10n.meUpNextIn(minutes),
            key: ValueKey('me-overview-next-soon-${c.id}'),
            style: theme.textTheme.labelLarge?.copyWith(color: MeTokens.of(context).accent, fontWeight: FontWeight.w800),
          ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '$day · ${format.wallTime(start)}–${format.wallTime(end)}',
          style: theme.textTheme.bodyLarge,
        ),
        Text(
          [kind, c.givenBy, c.businessName].where((w) => w.isNotEmpty).join(' · '),
          style: secondary,
        ),
        if (showZone) Text(l10n.meOverviewNextZone(zone), style: secondary),
        // #3634 -- the cancellation deadline in words, on the business's clock.
        if (c.cancelDeadline case final by? when c.state == CommitmentState.upcoming)
          Text(
            l10n.meCommitmentCancelBy(
              '${format.dates(DateShape.weekdayMonthDay).format(wall(by))} ${format.wallTime(wall(by))}',
            ),
            key: ValueKey('me-overview-next-cancel-by-${c.id}'),
            style: secondary,
          ),
        const SizedBox(height: AppSpacing.sm),
        // #4921 -- the action itself, first; Details beside it while the action is not already Details.
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _NextAction(commitment: c, checkIn: checkIn),
            if (c.canCheckIn && c.kind != CommitmentKind.session)
              TextButton(
                key: const ValueKey('me-overview-next-details'),
                style: TextButton.styleFrom(minimumSize: const Size(0, PersonalShellMetrics.minTarget)),
                onPressed: () => context.go(meDataRoute(view: MeDataView.reservations)),
                child: Text(l10n.bookingOpenDetails),
              ),
          ],
        ),
      ],
    );
  }
}

/// The one filled action of Next up: "Check in" while the window is open
/// (and it checks in), else "Details" (the booking, in My reservations).
class _NextAction extends StatefulWidget {
  const _NextAction({required this.commitment, required this.checkIn});

  final PersonalCommitment commitment;
  final Future<void> Function(String source, String id) checkIn;

  @override
  State<_NextAction> createState() => _NextActionState();
}

class _NextActionState extends State<_NextAction> {
  bool _busy = false;

  Future<void> _checkIn() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = context.l10n;
    final c = widget.commitment;
    setState(() => _busy = true);
    var done = false;
    try {
      await widget.checkIn(c.source, c.id);
      done = true;
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.info, 'me', 'personal_overview_sections: Object handled', error: e, stackTrace: st);
      // The host's refusal is said in words; My reservations says why.
    }
    messenger?.showSnackBar(SnackBar(
      content: Text(done
          ? l10n.myReservationsCheckInDone
          : l10n.myReservationsActionFailed),
    ));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // #3634 -- a class is checked in from its own place (S6); its details are in the person's calendar.
    final session = widget.commitment.kind == CommitmentKind.session;
    final open = widget.commitment.canCheckIn && !session;
    final me = MeTokens.of(context);
    return FilledButton(
      key: const ValueKey('me-overview-next-action'),
      // #4921 -- the primary action is an ink pill (ME_DESIGN_LANGUAGE §5.1).
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, PersonalShellMetrics.minTarget),
        backgroundColor: me.text,
        foregroundColor: me.surface,
        shape: const StadiumBorder(),
      ),
      onPressed: _busy
          ? null
          : open
              ? _checkIn
              : () => context.go(session ? MeCalendarEntry.path : meDataRoute(view: MeDataView.reservations)),
      child: Text(open ? l10n.myReservationsCheckIn : l10n.bookingOpenDetails),
    );
  }
}

/// Nothing booked in the window: one quiet sentence and the one filled
/// action, which opens the places to book in (the Places tab; its rows
/// book one space each).
class _NothingBooked extends StatelessWidget {
  const _NothingBooked({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(child: Text(l10n.meNextNothingWeek)),
        FilledButton(
          key: const ValueKey('me-overview-next-book'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, PersonalShellMetrics.minTarget),
          ),
          onPressed: () => context.go(Routes.meSpaces),
          child: Text(l10n.meNextBook),
        ),
      ],
    );
  }
}
