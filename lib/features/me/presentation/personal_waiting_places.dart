// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 PR 3b -- the places the person waits for, or that are offered to them, under Next up: each its own row, never a
// commitment (no check-in, no calendar entry). A row names its class, its business and its day on the business's own
// clock, so the person knows where they act; giving a place up asks first, naming all three, and taking an offered
// place books it on the place's own host. A lost answer can be sent again (the same request id); a refusal is said.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/time_zones.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/me_kit/me_business_date.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/open_modal.dart';
import '../application/personal_commitments.dart';
import '../domain/personal_commitment.dart';

/// The waiting places of Next up, with their heading; nothing when there are none.
class PersonalWaitingPlaces extends StatelessWidget {
  const PersonalWaitingPlaces({super.key, required this.places, required this.format, required this.afterChange});

  final List<PersonalWaitingPlace> places;
  final AppFormat format;

  /// Called after a place was given up or taken, so the lists are read again.
  final VoidCallback afterChange;

  @override
  Widget build(BuildContext context) {
    if (places.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('me-waiting-places'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(context.l10n.meWaitingTitle),
        for (final p in places) _WaitingRow(place: p, format: format, afterChange: afterChange),
      ],
    );
  }
}

class _WaitingRow extends ConsumerStatefulWidget {
  const _WaitingRow({required this.place, required this.format, required this.afterChange});

  final PersonalWaitingPlace place;
  final AppFormat format;
  final VoidCallback afterChange;

  @override
  ConsumerState<_WaitingRow> createState() => _WaitingRowState();
}

class _WaitingRowState extends ConsumerState<_WaitingRow> {
  bool _busy = false;

  DateTime _wall(DateTime instant) {
    final zone = widget.place.zone;
    return zone != null && TimeZones.isKnown(zone)
        ? tz.TZDateTime.from(instant, tz.getLocation(zone))
        : personalFormatOf(context).wall(instant);
  }

  String get _when => _day(_wall(widget.place.startsAt));

  String _day(DateTime wall) =>
      '${widget.format.dates(DateShape.weekdayMonthDay).format(wall)} ${widget.format.wallTime(wall)}';

  /// Until when an offered place is kept, with the day where that is not today.
  String _until(DateTime instant) {
    final at = _wall(instant), today = DateUtils.isSameDay(at, _wall(ref.watch(nowOfProvider)(widget.place.businessId)));
    return today ? widget.format.wallTime(at) : _day(at);
  }

  Future<void> _giveUp() async {
    final l10n = context.l10n;
    final p = widget.place;
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        content: Text(
          l10n.meWaitingGiveUpConfirm(p.label, p.businessName, _when),
          key: const ValueKey('me-waiting-give-up-question'),
        ),
        actions: [
          TextButton(
            key: const ValueKey('me-waiting-give-up-cancel'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('me-waiting-give-up-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l10n.meWaitingGiveUp),
          ),
        ],
      ),
    );
    if (agreed != true || !mounted) return;
    await _run(
      (commands) => commands.cancel(p.businessId, bookingId: p.id),
      done: l10n.meWaitingGivenUp(p.label),
    );
  }

  Future<void> _take() {
    final l10n = context.l10n;
    final p = widget.place;
    return _run(
      (commands) => commands.book(p.businessId, sessionId: p.sessionId, memberId: p.memberId!),
      done: l10n.meWaitingTaken(p.label, p.businessName),
    );
  }

  Future<void> _run(
    Future<SessionCommandOutcome> Function(SessionBookingCommands commands) act, {
    required String done,
  }) async {
    setState(() => _busy = true);
    final outcome = await act(ref.read(mySessionCommandsProvider(widget.place.host)));
    if (outcome is SessionCommandDone) widget.afterChange();
    if (!mounted) return;
    if (outcome is SessionCommandDone) {
      AppSnack.success(context, done);
    } else {
      AppSnack.error(context, context.l10n.myReservationsActionFailed);
    }
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, p = widget.place;
    // #4951 -- each act names its class to a screen reader, and is keyed by its host and booking
    final spoken = '${p.label}, $_when, ${p.businessName}';
    final key = '${p.host.installationId}-${p.id}';
    final status = p.offered
        ? l10n.meWaitingOfferedUntil(_until(p.offeredUntil!))
        : l10n.meWaitingPosition('${p.position ?? ''}');
    final start = _wall(p.startsAt);
    final (:from, :to) = meDayColumn(widget.format, start);
    return MeEntry(
      key: ValueKey('me-waiting-$key'),
      title: p.label,
      hue: MeTokens.of(context).sourceHueOf(p.businessId),
      standing: MeStanding.waiting,
      from: from,
      to: to,
      lines: [
        Text(
          [
            '${widget.format.dates(DateShape.weekday).format(start)}, ${widget.format.wallTime(start)}',
            p.businessName,
            ?businessDateWords(ref, l10n, widget.format, p.businessId),
          ].join(' · '),
        ),
        MeStandingWords(status, standing: MeStanding.waiting),
      ],
      // one under the other where large letters leave no room for both
      button: Wrap(
        alignment: WrapAlignment.end,
        children: [
          TextButton(
            key: ValueKey('me-waiting-give-up-$key'),
            onPressed: _busy ? null : _giveUp,
            child: Text(l10n.meWaitingGiveUp, semanticsLabel: l10n.sessionActOn(l10n.meWaitingGiveUp, spoken)),
          ),
          if (p.offered && p.memberId != null)
            FilledButton(
              key: ValueKey('me-waiting-take-$key'),
              onPressed: _busy ? null : _take,
              child: Text(l10n.meWaitingTake, semanticsLabel: l10n.sessionActOn(l10n.meWaitingTake, spoken)),
            ),
        ],
      ),
    );
  }
}
