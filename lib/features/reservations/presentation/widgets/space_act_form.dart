// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/lexicon.dart';
import '../../../../core/settings/booking_windows.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../plan/domain/half_day_windows.dart';
import '../../../workspace/domain/booking_granularity.dart';
import '../../domain/booking_gate.dart';
import '../../domain/picked_time.dart';
import '../../domain/space_act.dart';
import '../../domain/walk_up_window.dart';
import 'booking_range_text.dart';

/// THE action + derived-period core of the kiosk one-sheet (#529),
/// extracted for #622 so the app's scan flow offers the SAME options
/// under the SAME rules — one implementation, two completions: the
/// kiosk appends its badge reader, the signed-in app a confirm button.
///
/// Check in is preselected, the period ALREADY DERIVED from the
/// workspace settings (granularity + working hours, clamped to now),
/// and the rule it derives from is spelled out. [keyPrefix] keeps the
/// kiosk's historical widget keys ('kiosk-…') stable while other
/// surfaces get their own.
///
/// #5852 — it asks the [clock] itself for as long as it is open: what
/// begins now begins now, and a time that is over gives way to the next
/// possible one, which it says.
class SpaceActForm extends StatefulWidget {
  const SpaceActForm({
    super.key,
    required this.granularity,
    required this.clock,
    this.keyPrefix = 'space-act',
    this.footer,
    this.refusalOf,
    this.refusalTextOf,
    this.initialAction,
    this.windows = BookingWindows.defaults,
  });

  final BookingGranularity granularity;

  /// The clock of the business.
  final Clock clock;
  final String keyPrefix;

  /// Rendered under the form with the CURRENT choice — the reactive
  /// seam for blocked-space info and the completion affordance.
  final Widget Function(BuildContext context, SpaceActChoice choice)? footer;

  /// #814 — the booking gate for the CURRENT choice (check-out is never
  /// gated: leaving needs no window). A refusal is spelled out under the
  /// period and [SpaceActFormState.refusal] hands it to the completer —
  /// the kiosk's badge and the scan sheet's confirm both stop on it.
  final BookingRefusal? Function(SpaceActChoice choice)? refusalOf;
  final String Function(BookingRefusal refusal)? refusalTextOf;

  /// #1135 — the action to open on, when the caller knows something the
  /// form does not: that this member is ALREADY checked in on this seat,
  /// so the only move left is to leave. Null keeps the walk-up default,
  /// which is right for every other case.
  final SpaceAction? initialAction;

  /// #2486 -- the workspace's walk-up window and floor.
  final BookingWindows windows;

  @override
  State<SpaceActForm> createState() => SpaceActFormState();
}

/// One selectable day-part option (day-based granularity).
typedef _DayOption = ({String key, String label, DateTime start, DateTime end});

class SpaceActFormState extends State<SpaceActForm> {
  late SpaceAction _action = widget.initialAction ?? SpaceAction.checkIn;
  late DateTime _start;
  late DateTime _end;
  String? _dayKey;
  bool _checkInNow = true;

  /// The time the form goes by; [follow] takes it on.
  late DateTime _now = widget.clock.now();
  Timer? _minute;

  /// Whether the time shown took the place of one that had passed, until somebody chooses.
  bool _moved = false;

  bool get _dayBased => widget.granularity.isDayBased;

  /// Why the gate would refuse the current choice, or null.
  BookingRefusal? get refusal =>
      _action == SpaceAction.checkOut ? null : widget.refusalOf?.call(choice);

  int get _snap => widget.granularity.stepMinutes ?? 5;

  /// The form's one truth for completers (badge, confirm button):
  /// [SpaceActChoice.checkInNow] is only true for a reservation whose
  /// window has already begun — the "check in right away" switch.
  SpaceActChoice get choice => (
    action: _action,
    start: _start,
    end: _end,
    checkInNow:
        _action == SpaceAction.reserve &&
        !_start.isAfter(_now) &&
        _checkInNow,
  );

  @override
  void initState() {
    super.initState();
    _resetWindow();
    _minute = Timer.periodic(_clockTick, (_) => follow());
  }

  @override
  void dispose() {
    _minute?.cancel();
    super.dispose();
  }

  /// Goes on with the clock. True when the time shown was over and another one stands in its place now: whoever agreed to
  /// the one before is asked again.
  bool follow() {
    final was = _now;
    final now = widget.clock.now();
    // leaving books no time
    final over = _action != SpaceAction.checkOut && !_end.isAfter(now);
    setState(() {
      _now = now;
      if (over) {
        _resetWindow();
        _moved = true;
      } else if (_start.isBefore(now)) {
        // a beginning that was still ahead was chosen, one that was not is simply now
        _moved = _moved || _start.isAfter(was);
        _start = now;
      }
    });
    return over;
  }

  /// What somebody chooses by hand, at the time it is then.
  void _choose(VoidCallback choice) => setState(() {
    _now = widget.clock.now();
    _moved = false;
    choice();
  });

  /// The default window for the CURRENT action — derived, never asked:
  /// the day part the member is standing in (day-based) or the shared
  /// walk-up window, start clamped to now.
  void _resetWindow() {
    final options =
        _dayBased ? _dayOptions(labelled: false) : const <_DayOption>[];
    if (options.isNotEmpty) {
      final current = options.firstWhere(
        (o) => !o.start.isAfter(_now) && o.end.isAfter(_now),
        orElse: () => options.first,
      );
      _dayKey = current.key;
      _start = current.start;
      _end = current.end;
    } else {
      final window = walkUpWindow(widget.granularity, _now, windows: widget.windows);
      _start = window.start.isBefore(_now) ? _now : window.start;
      _end = window.end;
    }
  }

  /// Today's bookable day parts, already clamped to now, [labelled] from
  /// the context; initState asks for the keys only.
  List<_DayOption> _dayOptions({required bool labelled}) {
    // #1277 — initState calls this for the KEYS ONLY, before dependencies
    // are available, and reading `Localizations` there is illegal (it
    // asserts in the app, not only in tests): no context then, and the
    // labels are the ARB's English, which nobody reads.
    final ctx = labelled ? context : null;
    final l10n = labelled ? context.l10n : englishL10n;
    final now = _now;
    final morning = HalfDayWindows.morningAt(now);
    final afternoon = HalfDayWindows.afternoonAt(now);
    final fullDay = HalfDayWindows.fullDayAt(now);
    DateTime clamp(DateTime start) => start.isBefore(now) ? now : start;
    final options = <_DayOption>[
      if (widget.granularity != BookingGranularity.fullDay &&
          morning.end.isAfter(now))
        (
          key: 'morning',
          label: lexiconText(ctx, key: 'planMorningChip', fallback: l10n.planMorningChip),
          start: clamp(morning.start),
          end: morning.end,
        ),
      if (widget.granularity != BookingGranularity.fullDay &&
          afternoon.end.isAfter(now))
        (
          key: 'afternoon',
          label: lexiconText(ctx, key: 'planAfternoonChip', fallback: l10n.planAfternoonChip),
          start: clamp(afternoon.start),
          end: afternoon.end,
        ),
      if (fullDay.end.isAfter(now))
        (
          key: 'day',
          label: l10n.planFullDayChip,
          start: clamp(fullDay.start),
          end: fullDay.end,
        ),
    ];
    if (options.isNotEmpty) return options;
    // After the working day: the walk-up overtime rule — now → the end
    // the shared window computes.
    final overtime = walkUpWindow(widget.granularity, now, windows: widget.windows);
    return [
      (
        key: 'rest',
        label: l10n.kioskRestOfDay,
        start: overtime.start,
        end: overtime.end,
      ),
    ];
  }

  Future<void> _pickTime({required bool isStart}) async {
    final base = isStart ? _start : _end;
    final picked = await showAppTimePicker(
      context: context,
      // the clock of the business, which the picked time is read on below
      initialTime: TimeOfDay.fromDateTime(WorkspaceTime.wall(base)),
    );
    if (picked == null || !mounted) return;
    final now = widget.clock.now();
    // Snap DOWN to the workspace grid, then keep the window inside
    // today and after now — the act books the day you are standing in.
    final minutes = (picked.hour * 60 + picked.minute) ~/ _snap * _snap;
    // #1082 — on the WORKSPACE clock. A bare DateTime here is the
    // device's, and it was then compared against `now` and assigned to
    // `_start`/`_end`, which are workspace instants.
    var at = pickedInstantAt(WorkspaceTime.dateOf(now), minutes ~/ 60, minutes % 60);
    _choose(() {
      if (isStart) {
        if (at.isBefore(now)) at = now;
        _start = at;
        if (!_end.isAfter(_start)) {
          _end = _start.add(Duration(minutes: _snap));
        }
      } else {
        if (!at.isAfter(_start)) at = _start.add(Duration(minutes: _snap));
        _end = at;
      }
    });
  }

  /// The rule the derived window follows, spelled out — the settings
  /// ARE the explanation ("include the settings on which base the
  /// check-in must be done").
  String _basisLine(AppLocalizations l10n, AppFormat format) {
    final granularityLabel = switch (widget.granularity) {
      BookingGranularity.flexible =>
        l10n.availabilityGranularityFlexible,
      BookingGranularity.halfDay =>
        l10n.availabilityGranularityHalfDay,
      BookingGranularity.minutes5 =>
        l10n.availabilityGranularity5,
      BookingGranularity.minutes15 =>
        l10n.availabilityGranularity15,
      BookingGranularity.minutes30 =>
        l10n.availabilityGranularity30,
      BookingGranularity.minutes60 =>
        l10n.availabilityGranularity60,
      BookingGranularity.fullDay =>
        l10n.availabilityGranularityFullDay,
      BookingGranularity.hours =>
        l10n.availabilityGranularityHours,
    };
    String range(({DateTime start, DateTime end}) w) =>
        '${format.wallTime(w.start)}–${format.wallTime(w.end)}';
    final now = _now;
    final hours = widget.granularity == BookingGranularity.halfDay
        ? '${range(HalfDayWindows.morningAt(now))} / '
              '${range(HalfDayWindows.afternoonAt(now))}'
        : range(HalfDayWindows.fullDayAt(now));
    return l10n.kioskBasis(granularityLabel, hours);
  }

  /// The room above the time, which says when it took the place of one that had passed.
  Widget _abovePeriod(String prefix, AppLocalizations l10n) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: !_moved
        ? null
        : Semantics(
            liveRegion: true,
            child: InlineBanner(
              key: ValueKey('$prefix-period-moved'),
              icon: Icons.update,
              severity: InlineBannerSeverity.info,
              text: l10n.spaceActTimeMoved,
            ),
          ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = appFormatOf(context);
    final prefix = widget.keyPrefix;
    final booksWindow = _action != SpaceAction.checkOut;
    final offerCheckIn =
        _action == SpaceAction.reserve && !_start.isAfter(_now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The action — Check in preselected: the walk-up's one truth.
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              key: ValueKey('$prefix-check-in'),
              // #1191 — the chip's own tick would land on this.
              showCheckmark: false,
              avatar: const Icon(Icons.login_outlined, size: 18),
              label: Text(l10n.kioskCheckIn),
              selected: _action == SpaceAction.checkIn,
              onSelected: (_) => _choose(() {
                _action = SpaceAction.checkIn;
                _resetWindow();
              }),
            ),
            ChoiceChip(
              key: ValueKey('$prefix-reserve'),
              // #1191 — the chip's own tick would land on this.
              showCheckmark: false,
              avatar: const Icon(Icons.event_available_outlined, size: 18),
              label: Text(l10n.shellReserveButton),
              selected: _action == SpaceAction.reserve,
              onSelected: (_) => _choose(() {
                _action = SpaceAction.reserve;
                _resetWindow();
              }),
            ),
            ChoiceChip(
              key: ValueKey('$prefix-check-out'),
              // #1191 — the chip's own tick would land on this.
              showCheckmark: false,
              avatar: const Icon(Icons.logout_outlined, size: 18),
              label: Text(l10n.kioskCheckOut),
              selected: _action == SpaceAction.checkOut,
              onSelected: (_) => _choose(() => _action = SpaceAction.checkOut),
            ),
          ],
        ),
        if (booksWindow) ...[
          const SizedBox(height: AppSpacing.md),
          if (_dayBased)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in _dayOptions(labelled: true))
                  ChoiceChip(
                    key: ValueKey('$prefix-period-${option.key}'),
                    label: Text(option.label),
                    selected: _dayKey == option.key,
                    // Checking in = being there now: a part of the day
                    // that has not begun cannot be checked into.
                    onSelected:
                        _action == SpaceAction.checkIn &&
                            option.start.isAfter(_now)
                        ? null
                        : (_) => _choose(() {
                            _dayKey = option.key;
                            _start = option.start;
                            _end = option.end;
                          }),
                  ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: ValueKey('$prefix-period-start'),
                    icon: const Icon(Icons.schedule_outlined),
                    // Check-in starts the moment the act confirms.
                    onPressed: _action == SpaceAction.checkIn
                        ? null
                        : () => _pickTime(isStart: true),
                    label: Text(
                      l10n.planFromTermTime(lexiconText(context, key: 'planFromLabel', fallback: l10n.planFromLabel),
                          format.wallTime(WorkspaceTime.wall(_start))),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    key: ValueKey('$prefix-period-end'),
                    icon: const Icon(Icons.schedule),
                    onPressed: () => _pickTime(isStart: false),
                    label: Text(
                      l10n.planToTime(
                          format.wallTime(WorkspaceTime.wall(_end))),
                    ),
                  ),
                ),
              ],
            ),
          _abovePeriod(prefix, l10n),
          Text(
            bookingRangeText(context, format, l10n, _start, _end),
            key: ValueKey('$prefix-period-range'),
            style: theme.textTheme.bodyMedium?.emphasised,
          ),
          if (offerCheckIn)
            SwitchListTile(
              key: ValueKey('$prefix-period-checkin-now'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(l10n.kioskCheckInRightAway),
              value: _checkInNow,
              onChanged: (value) => setState(() => _checkInNow = value),
            ),
          if (refusal case final refusal?)
            Padding(
              padding: const EdgeInsets.only(top: KitMetrics.chipInset),
              child: Row(
                key: ValueKey('$prefix-gate-refusal'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline,
                      size: 18, color: theme.colorScheme.error),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      widget.refusalTextOf?.call(refusal) ??
                          (l10n.bookingGateBlocked),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.error),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.xs),
          // The rule behind the numbers — settings transparency.
          Text(
            _basisLine(l10n, format),
            key: ValueKey('$prefix-basis'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (widget.footer case final footer?) footer(context, choice),
      ],
    );
  }
}

/// How often the open form looks at the clock; what completes it looks once more.
const Duration _clockTick = Duration(minutes: 1);
