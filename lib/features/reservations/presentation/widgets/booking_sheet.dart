// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/lexicon.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/calendar_days.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../plan/presentation/widgets/seat_accessory_row.dart';
import '../../../workspace/domain/booking_granularity.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/booking_gate.dart' show BookingRefusal;
import '../../domain/picked_time.dart';
import '../../domain/reservation_repository.dart';
import 'booking_review_summary.dart';
import 'booking_sheet/booking_choice.dart';
import 'booking_sheet/booking_duration_slider.dart';
import 'booking_sheet/booking_period_chips.dart';
import 'booking_sheet/booking_refusal_row.dart';
import 'booking_sheet/booking_repeat_options.dart';
import 'booking_sheet/booking_series_consequences.dart';
import 'booking_sheet/booking_sheet_rules.dart';
import 'booking_sheet_parts.dart';

export 'booking_sheet/booking_choice.dart';
export 'booking_sheet/booking_series_consequences.dart' show SeriesDraft, SeriesPreviewOf;

/// Bottom-sheet body for booking a seat (#206): walk-up check-in or a
/// punctual reservation. The **period is editable right here** — a
/// granularity-aware picker matching the workspace configuration
/// (Morning/Afternoon/Full day under half-days, From/To under minute
/// grids and flexible, a locked Full day under full-day granularity) —
/// alongside the "Book for" picker (#106), the **repeat** picker (spec
/// §5.2) and the owner/admin blocking affordance (#161).
///
/// Pure presentation: pops with a [BookingChoice] (or null on dismiss);
/// the caller runs the repository calls and maps errors.
class BookingSheet extends StatefulWidget {
  const BookingSheet({
    super.key,
    this.seatId,
    required this.seatName,
    this.resourceContext = const [],
    this.timezone,
    this.resourcePriceLabel,
    required this.start,
    required this.initialEnd,
    required this.cap,
    required this.capped,
    this.granularity = BookingGranularity.flexible,
    this.walkUp = true,
    this.liveWindow = false,
    this.fixedEnd = false,
    this.members = const [],
    this.myMemberId,
    this.allowSeries = true,
    this.maxSeriesDays,
    this.allowBlocking = false,
    this.refusalOf,
    this.refusalTextOf,
    this.walkUpOption,
    this.now,
    this.overlaps,
    this.onFieldCommitted,
    this.previewSeries,
  });

  /// #5232 — which dates a repeat would book, asked as the member edits it;
  /// null shows no preview (the submission still names failing dates).
  final SeriesPreviewOf? previewSeries;

  /// #1865 — told WHICH field a person committed ('time', 'for_whom',
  /// 'repeat', 'check_in'), never its value; the task recorder's seam.
  final void Function(String field)? onFieldCommitted;

  /// Null for a WHOLE-SPACE booking (0065): the sheet then shows no
  /// accessory row; [seatName] carries the space's name either way.
  final String? seatId;
  final String seatName;
  final List<String> resourceContext;
  final String? timezone;
  final String? resourcePriceLabel;
  final DateTime start;
  final DateTime initialEnd;
  final DateTime? cap;
  final bool capped;

  /// The workspace booking granularity (#200/0032): drives which period
  /// picker the sheet shows so the choice always fits the configuration.
  final BookingGranularity granularity;

  /// True: the sheet STARTS as a live walk-up (check in now). False: a
  /// punctual reservation. With [walkUpOption] the member switches
  /// between the two; the confirmed one is [BookingChoice.walkUp].
  final bool walkUp;

  /// #2016 — offers "Check in now" beside "Reserve" as an explicit
  /// choice. Null: the sheet has one action only.
  final WalkUpOption? walkUpOption;

  /// #2016 — this moment, when known: the "check in right away" switch
  /// then follows the window being EDITED (it shows only while that
  /// window contains now), not the one the hub browsed when it opened.
  final DateTime? now;

  /// #2016 — whether the seat is already taken somewhere in a window: a
  /// reservation that overlaps another booking cannot be confirmed.
  final bool Function(DateTime start, DateTime end)? overlaps;

  /// #772 — the browsed window CONTAINS this very moment: the plain
  /// reserve gains a "check in right away" switch (on by default), so
  /// the Morning chip during the morning can check a member in — the
  /// map then matches what the seat-QR sheet always could.
  final bool liveWindow;

  /// Day-based granularity (#201): the window covers a canonical day
  /// window, edited via the period chips rather than a free "Until".
  final bool fixedEnd;

  /// Active members an admin can book for (#106); empty for non-admins
  /// or when the bookForOthers feature is off (#146).
  final List<({String id, String name})> members;
  final String? myMemberId;

  /// Series booking feature gate (#146): false hides the repeat picker.
  final bool allowSeries;

  /// The workspace's `max_series_days`, the latest end the repeat picker offers; null (unread) is the server's default.
  final int? maxSeriesDays;

  /// Seat-blocking affordance (#161): true adds "Make not reservable" for
  /// owners and delegated admins.
  final bool allowBlocking;

  /// #814 — the booking gate, asked for every window the member picks:
  /// a refusal disables the confirm button and names its reason. Null
  /// (feature off) keeps the server as the only judge.
  final BookingRefusal? Function(DateTime start, DateTime end, {required bool walkUp})?
      refusalOf;
  final String Function(BookingRefusal refusal)? refusalTextOf;

  @override
  State<BookingSheet> createState() => _BookingSheetState();
}

class _BookingSheetState extends State<BookingSheet> {
  // OFF by default: a live window must stay bookable as a plain
  // reservation — checking in is the member's explicit extra gesture.
  bool _checkInNow = false;
  late bool _walkUp = widget.walkUp;
  late DateTime _start = widget.walkUp && widget.walkUpOption != null
      ? widget.walkUpOption!.start
      : widget.start;
  late DateTime _end = widget.walkUp && widget.walkUpOption != null
      ? widget.walkUpOption!.end
      : widget.initialEnd;

  /// #2016 — the reservation draft kept aside while the member looks at
  /// the walk-up, so switching back restores what they had chosen.
  late ({DateTime start, DateTime end}) _reserveDraft = (
    start: widget.start,
    end: widget.initialEnd,
  );

  DateTime? get _cap => _walkUp && widget.walkUpOption != null
      ? widget.walkUpOption!.cap
      : widget.cap;
  bool get _capped => _walkUp && widget.walkUpOption != null
      ? widget.walkUpOption!.capped
      : widget.capped;

  /// #772/#2016 — the edited window contains this very moment.
  bool get _liveWindow => bookingWindowIsLive((start: _start, end: _end),
      walkUp: _walkUp, now: widget.now, opened: widget.liveWindow);

  void _setMode(bool walkUp) {
    final option = widget.walkUpOption;
    if (option == null || walkUp == _walkUp) return;
    setState(() {
      if (walkUp) {
        _reserveDraft = (start: _start, end: _end);
        _start = option.start;
        _end = option.end;
        _pattern = null;
      } else {
        _start = _reserveDraft.start;
        _end = _reserveDraft.end;
      }
      _walkUp = walkUp;
      _checkInNow = false;
    });
  }
  SeriesPattern? _pattern;
  late DateTime _until = addCalendarDays(widget.start, 28);
  // #638 — the subject defaults to me, unless the roster offered leaves me out.
  late String? _forMemberId = initialBookingSubject(widget.members, widget.myMemberId);

  bool get _forOther =>
      _forMemberId != null && _forMemberId != widget.myMemberId;
  /// The workspace-local day the booking sits on (canonical windows).
  DateTime get _day => WorkspaceTime.dateOf(widget.start);

  void _selectWindow(({DateTime start, DateTime end}) w) {
    setState(() {
      _start = w.start;
      _end = w.end;
    });
    widget.onFieldCommitted?.call('time');
  }

  /// #574 — minute-grid workspaces get the SLIDER: the duration in the
  /// workspace's own steps, walk-up and punctual alike (a 10:00 arrival
  /// under a 5-minute grid slides to "until 12:00" in 5-minute ticks).
  int? get _gridStep => switch (widget.granularity) {
        BookingGranularity.minutes5 ||
        BookingGranularity.minutes15 ||
        BookingGranularity.minutes30 ||
        BookingGranularity.minutes60 =>
          widget.granularity.stepMinutes,
        _ => null,
      };

  /// #638 — the actor must always SEE who the booking lands on.
  bool get _offersMemberChoice => offersBookingSubjectChoice(widget.members, widget.myMemberId);

  // Half-day granularity offers the three canonical windows (hours
  // offers them as shortcuts too, #446); full-day is a single locked
  // window; a walk-up keeps its computed end — except under hours,
  // where the implicit reservation lets the user set its end.
  bool get _showHalfDayPicker => !_walkUp &&
      (widget.granularity == BookingGranularity.halfDay ||
          widget.granularity == BookingGranularity.hours);
  bool get _showTimePickers => !_walkUp && !widget.fixedEnd;
  bool get _hoursWalkUp => _walkUp &&
      widget.granularity == BookingGranularity.hours;
  bool get _showRepeat => !_walkUp && !_forOther && widget.allowSeries;
  bool get _offerModes => widget.walkUpOption != null && !_forOther;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final words = l10n;
    final timeFormat = appFormatOf(context); // #1150
    final gridStep = _gridStep;
    final maxDuration =
        gridStep == null ? 0 : _maxDurationMinutes(gridStep);
    final showDurationSlider =
        gridStep != null && maxDuration >= gridStep && !widget.fixedEnd;
    // #814 — asked on EVERY build: the window changes with each chip,
    // picker and slider tick, and the verdict must follow it.
    final refusal = widget.refusalOf?.call(_start, _end, walkUp: _walkUp);
    // #2016 — a reservation may not overlap another booking on the seat;
    // a walk-up is already capped at the next one.
    final overlap =
        !_walkUp && (widget.overlaps?.call(_start, _end) ?? false);

    return BookingSheetFrame(
      action: _confirmButton(l10n, blocked: refusal != null || overlap),
      children: [
            _titleRow(l10n),
            if (_offerModes) ...[
              const SizedBox(height: AppSpacing.sm),
              BookingModeSelector(key: const ValueKey('booking-sheet-booking-mode-selector'), walkUp: _walkUp, onChanged: _setMode),
            ],
            if (_offerModes)
              Text(words.uxBookingModesHelp,
                style: Theme.of(context).textTheme.bodySmall),
            _dropsRepeatNotice(words),

            _summary(l10n),
            if (widget.seatId != null)
              SeatAccessoryRow(seatId: widget.seatId!),
            // ── period (fits the workspace granularity) ──
            if (_showHalfDayPicker) ...[
              const SizedBox(height: AppSpacing.sm),
              BookingPeriodChips(day: _day, window: (start: _start, end: _end), onSelect: _selectWindow),
            ],
            if (_showTimePickers) ...[
              _fromTile(l10n),
              _untilTile(l10n),
            ],
            if (showDurationSlider)
              BookingDurationSlider(window: (start: _start, end: _end), step: gridStep, longest: maxDuration, onEnd: _slideEnd),
            // #446 hours walk-up: the check-in creates the reservation
            // implicitly — the start is "now", the end is the user's to
            // fill (prefilled with the end of the working day).
            if (_hoursWalkUp) _untilTile(l10n),
            if (_offersMemberChoice) _memberPicker(l10n),

            if (_capped && _cap != null)
              Text(
                l10n.planCappedByNext(
                      timeFormat.time(_cap!),
                    ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (overlap) const BookingOverlapNotice(),
            if (refusal != null) BookingRefusalRow(text: _refusalText(refusal, l10n)),
            if (_showRepeat)
              BookingRepeatOptions(repeat: (pattern: _pattern, until: _until), first: widget.start,
                  // recorder-key-exempt: a section, not a control; its dropdown and date tile carry their keys
                  maxSeriesDays: widget.maxSeriesDays, onChanged: _setRepeat),
            _seriesPreview(),
            if (_liveWindow && !_offerModes) _checkInSwitch(l10n), // #3284 one "present"
            if (widget.seatId != null) BookingRateOption(seatId: widget.seatId!),
            if (widget.allowBlocking)
              BookingManagementOptions(onBlock: () => Navigator.of(context).pop(
                BookingChoice(_start, _end, null, null, null, block: true))),
      ],
    );
  }

  /// #5232 — while a repeat is chosen, what switching to the walk-up drops.
  Widget _dropsRepeatNotice(AppLocalizations words) => _offerModes && !_walkUp && _pattern != null
      ? Text(words.uxBookingModeDropsRepeat, key: const ValueKey('booking-mode-drops-repeat'),
          style: Theme.of(context).textTheme.bodySmall)
      : const SizedBox.shrink();

  /// #5232 — what the chosen repeat commits to, before the Reserve button.
  Widget _seriesPreview() {
    final pattern = _pattern;
    final preview = widget.previewSeries;
    if (!_showRepeat || pattern == null || preview == null) return const SizedBox.shrink();
    return BookingSeriesConsequences(preview: preview, dateOf: WorkspaceTime.dateOf,
        draft: (start: _start, end: _end, pattern: pattern, until: _until),
        allowanceMemberId: _hasProviderScope(context) ? _forMemberId : null);
  }

  void _slideEnd(DateTime end) {
    setState(() => _end = end);
    widget.onFieldCommitted?.call('time');
  }

  void _setRepeat(({SeriesPattern? pattern, DateTime until}) repeat) {
    setState(() {
      _pattern = repeat.pattern;
      _until = repeat.until;
    });
    widget.onFieldCommitted?.call('repeat');
  }

  String _refusalText(BookingRefusal refusal, AppLocalizations l10n) =>
      widget.refusalTextOf?.call(refusal) ?? l10n.bookingGateBlocked;

  Widget _confirmButton(AppLocalizations l10n, {required bool blocked}) =>
      FilledButton(
              key: const ValueKey('booking-confirm'),
              onPressed: blocked
                  ? null
                  : () => Navigator.of(context).pop(
                BookingChoice(
                  checkInNow: _liveWindow && !_offerModes && _checkInNow,
                  walkUp: _walkUp,
                  _start,
                  _end,
                  _forOther ? null : _pattern,
                  _forOther || _pattern == null ? null : _until,
                  _forMemberId,
                ),
              ),
              child: _forOther
                  ? _BookForOtherLabel(memberId: _forMemberId!, hasScope: _hasProviderScope(context))
                  : Text(
                      _walkUp
                          ? (lexiconText(context, key: 'planCheckInButton', fallback: l10n.planCheckInButton))
                          : _reserveText(context, l10n),
                    ),
            );

  Widget _titleRow(AppLocalizations l10n) => Row(children: [
              Expanded(
                child: Text(
                  widget.seatName.isEmpty
                      ? (lexiconText(context, key: 'planCheckInTitle', fallback: l10n.planCheckInTitle))
                      : widget.seatName,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              // #763 — ONE dot for the whole sheet, beside its header.
              // The kiosk never opens this sheet (its wall flow is
              // SpaceActForm), and pure-widget tests pump it without a
              // ProviderScope: no scope, no dot.
              BookingSheetActions(helpDot: _hasProviderScope(context)),
            ]);

  Widget _summary(AppLocalizations l10n) => BookingReviewSummary(
              resource: [...widget.resourceContext, widget.seatName],
              resourcePriceLabel: widget.resourcePriceLabel,
              allowance: _forMemberId == null || !_hasProviderScope(context) ? null
                  : (memberId: _forMemberId!, period: _day.toIso8601String().substring(0, 7)),
              person: widget.members.where((m) => m.id == _forMemberId)
                  .firstOrNull?.name ?? l10n.levelAssignMyself,
              window: (start: _start, end: _end), timezone: widget.timezone, walkUp: _walkUp,
              today: WorkspaceTime.dateOf(widget.now ?? widget.start),
              recurrence: _pattern == null || _forOther
                  ? seriesPatternLabel(l10n, null)
                  : '${seriesPatternLabel(l10n, _pattern)} · '
                      '${appFormatOf(context).date(_until)}',
            );

  Widget _memberPicker(AppLocalizations l10n) => AppDropdownField<String>(
                key: const ValueKey('booking-for-member'),
                label: lexiconText(context, key: 'planBookForLabel', fallback: l10n.planBookForLabel),
                value: _forMemberId,
                items: [for (final m in widget.members) (m.id, m.name)],
                onChanged: (id) {
                  // #2016 — a walk-up is the actor sitting down; booking
                  // for someone else is a reservation.
                  if (id != widget.myMemberId) _setMode(false);
                  setState(() => _forMemberId = id);
                  widget.onFieldCommitted?.call('for_whom');
                },
              );

  Widget _checkInSwitch(AppLocalizations l10n) => SwitchListTile(
                key: const ValueKey('booking-check-in-now'),
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.kioskCheckInRightAway),
                subtitle: Text(l10n.uxBookingCheckInHelp),
                value: _checkInNow,
                onChanged: (v) {
                  setState(() => _checkInNow = v);
                  widget.onFieldCommitted?.call('check_in');
                },
              );

  /// The "until" tile (#446: also the one input of an hours walk-up).
  Widget _untilTile(AppLocalizations l10n) => BookingTimeTile(
                key: const ValueKey('booking-until-tile'),
                label: l10n.planUntilLabel,
                value: _end,
                onPicked: (t) {
                  final end = endAfterUntilPick(_snap(pickedInstantAt(_day, t.hour, t.minute)), start: _start, cap: _cap);
                  setState(() => _end = end);
                  widget.onFieldCommitted?.call('time');
                },
              );

  Widget _fromTile(AppLocalizations l10n) => BookingTimeTile(
                key: const ValueKey('booking-from-tile'),
                label: lexiconText(context, key: 'planFromLabel', fallback: l10n.planFromLabel),
                value: _start,
                onPicked: (t) {
                  final next = windowAfterFromPick(_snap(pickedInstantAt(_day, t.hour, t.minute)), end: _end, slot: _slot);
                  setState(() {
                    _start = next.start;
                    _end = next.end;
                  });
                  widget.onFieldCommitted?.call('time');
                },
              );

  /// Whether a Riverpod scope is above this sheet (#763): the scope's
  /// inherited widget is private, so probing means asking for the
  /// container and treating the StateError as "none".
  bool _hasProviderScope(BuildContext context) {
    try {
      ProviderScope.containerOf(context, listen: false);
      return true;
    } on StateError catch (e, st) {
      TraceLogger.instance.log(TraceLevel.info, 'reservations', 'booking_sheet: StateError handled', error: e, stackTrace: st);
      return false;
    }
  }

  /// The longest grid-aligned duration from [_start] (#574), up to the day's last slot on the workspace clock.
  int _maxDurationMinutes(int step) => longestGridMinutes(_start,
      cap: _cap, lastSlot: WorkspaceTime.at(_day.year, _day.month, _day.day, 23, 45), step: step);

  Duration get _slot => Duration(
        minutes: widget.granularity.stepMinutes ?? 15,
      );

  DateTime _snap(DateTime t) {
    // #638 — the shared grid rule; no surface snaps on its own any more.
    // #1082 — and it snaps ON THE WORKSPACE CLOCK: `t` is a workspace
    // instant, so its components are workspace wall-clock and the
    // snapped result must be rebuilt in that zone, not the device's.
    final m = widget.granularity.snapMinutesOfDay(t.hour * 60 + t.minute);
    return pickedInstantAt(t, m ~/ 60, m % 60);
  }
}

/// The word of the button that books.
String _reserveText(BuildContext context, AppLocalizations l10n) =>
    lexiconText(context, key: 'planReserveButton', fallback: l10n.planReserveButton);

/// The button's words when booking for [memberId]: a person without an account
/// cannot confirm the booking, so it is reserved; anybody else is asked.
class _BookForOtherLabel extends StatelessWidget {
  const _BookForOtherLabel({required this.memberId, required this.hasScope});

  final String memberId;

  /// Whether the members can be read here.
  final bool hasScope;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (!hasScope) return Text(l10n.planSendForConfirmation);
    return Consumer(
      builder: (context, ref, _) => Text(
        (ref.watch(workspaceMembersProvider).settled ?? const <Member>[])
                .any((m) => m.id == memberId && m.isManaged)
            ? _reserveText(context, l10n)
            : l10n.planSendForConfirmation,
      ),
    );
  }
}
