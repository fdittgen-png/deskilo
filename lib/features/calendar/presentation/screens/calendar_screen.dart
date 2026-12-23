// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_hint.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/motion/motion.dart';
import '../../../../core/theme/app_elevation.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_frame.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/controls_beside.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../core/ui/kit/row_menu.dart';
import '../../../../core/ui/motion.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/providers/event_providers.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../../../reservations/domain/reservation.dart';
import '../../../reservations/presentation/widgets/invoiced_rental_cancel.dart';
import '../../../reservations/presentation/widgets/reservation_detail_sheet.dart';
import '../../../reservations/providers/reservation_providers.dart';
import '../../../task_recorder/application/booking_observation.dart';
import '../../../task_recorder/application/calendar_observation.dart';
import '../../../task_recorder/domain/action_registry.dart';
import '../../../task_recorder/presentation/recorder_seam.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../widgets/day_timeline.dart';
import 'calendar_screen/calendar_month_card.dart';
import 'calendar_screen/calendar_month_navigator.dart';
import 'calendar_screen/calendar_screen_rules.dart';
import 'calendar_screen/calendar_whose_and_view.dart';

/// Reservations calendar (spec §6): month grid with markers + day list.
/// Every member can switch between their own bookings and everyone's: the
/// Plan tab and the Reserve hub's week grid already show the whole
/// community's occupancy to everybody, so gating this toggle on
/// canAdminister only hid one view of information that was never private.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late DateTime _month;
  late DateTime _selectedDay;
  bool _everyone = false;

  /// #187: selected-day area as timeline instead of list. Session-only —
  /// deliberately a plain State field, no persistence.
  bool _timeline = false;

  /// #611 — the sense of the last month navigation (+1 next, -1
  /// previous): the month grid slides in from that side.
  int _monthDelta = 1;

  void _goToMonth(int delta) {
    recordTaskStep(ref, RecorderActions.calendarMove,
        payload: {'direction': calendarDirection(delta)}); // #1881 B
    _changeMonth(delta);
  }

  void _changeMonth(int delta) => setState(() {
        _monthDelta = delta;
        _month = monthAfter(_month, delta);
      });

  @override
  void initState() {
    super.initState();
    // #3659 — the business's today, not the device's.
    final today = WorkspaceTime.dateOf(ref.read(clockProvider).now());
    _month = DateTime(today.year, today.month);
    _selectedDay = today;
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<Reservation> _visible(
    List<Reservation> reservations,
    String? myMemberId,
  ) {
    return reservations
        .where((r) => r.isActive)
        .where((r) => _everyone || r.memberId == myMemberId)
        .toList();
  }

  /// Detail sheet + "Show on plan" jump — via the shared helper that
  /// owns the popped-target handling (#182/#422). Cancel actions stay in
  /// the row's menu ([_cancelActions]).
  Future<void> _detailSheet(Reservation reservation) =>
      showReservationDetail(context, ref, reservation);

  /// #4795 -- the row's cancel actions (its RowMenu): this booking, or this one and the series' following.
  List<RowAction> _cancelActions(Reservation reservation) {
    final l10n = context.l10n;
    return [
      RowAction(
        id: 'plan-cancel-reservation-button',
        icon: Icons.cancel_outlined,
        destructive: true,
        label: reservation.seriesId == null ? l10n.planCancelReservationButton : l10n.calendarCancelOccurrence,
        // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
        onSelected: () => _cancel(reservation, ReservationCancelScope.single),
      ),
      if (reservation.seriesId != null)
        RowAction(
          id: 'cancel-following',
          icon: Icons.fast_forward_outlined,
          destructive: true,
          label: l10n.calendarCancelFollowing,
          // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
          onSelected: () => _cancel(reservation, ReservationCancelScope.following),
        ),
    ];
  }

  /// Cancels [reservation], or with it those after it in its series, as [choice] says; the menu was the question, unless the
  /// booking is a rental on an invoice, which is asked about first.
  Future<void> _cancel(Reservation reservation, ReservationCancelScope choice) async {
    final l10n = context.l10n;
    final goAhead = await askBeforeCancelling(context, reservation);
    if (goAhead == null || !mounted) return;
    final repo = ref.read(reservationRepositoryProvider);
    // #1881 B — the task recorder: the attempt before, its result after.
    final attempt = recordTaskAttempt(
        ref, RecorderActions.calendarCancelReservation,
        payload: {'repeat': choice.repeat});
    try {
      if (choice == ReservationCancelScope.single) {
        await repo.cancel(reservation.id);
      } else {
        await repo.cancelSeries(
          reservation.seriesId!,
          from: reservation.startsAt,
        );
      }
    } on Object catch (e, st) {
      attempt?.resolveWith(errorObservation(e,
          refused: RecorderOutcomes.reservationRefused,
          unknown: RecorderOutcomes.reservationUnknown));
      debugPrint('cancel failed: $e\n$st');
      TraceLogger.instance.error('calendar', 'reservation cancel failed',
          error: e, stackTrace: st);
      if (!mounted) return;
      AppSnack.error(
        context,
        l10n.workspaceGenericError,
      );
      return;
    }
    attempt?.resolve(RecorderOutcomes.cancelled);
    invalidateBookingData(ref);
    goAhead.cancelled();
  }

  void _setWhose(bool everyone) {
    recordTaskStep(ref, RecorderActions.calendarChooseWhose,
        payload: {'calendar_of': everyone ? 'everyone' : 'mine'}); // #1881 B
    setState(() => _everyone = everyone);
  }

  void _setView(bool timeline) {
    recordTaskStep(ref, RecorderActions.calendarSwitchView, payload: {'view_mode': timeline ? 'timeline' : 'list'});
    setState(() => _timeline = timeline);
  }

  void _selectDay(DateTime day) {
    recordTaskStep(ref, RecorderActions.calendarSelectDay, payload: {
      'date_relation': dateRelation(day, WorkspaceTime.dateOf(ref.read(clockProvider).now())),
    }); // #1881 B
    setState(() => _selectedDay = day);
  }

  /// The month on its card; [visible] marks its days.
  Widget _monthCard(List<Reservation> visible, String? myMemberId) => CalendarMonthCard(
        slide: (month: _month, key: monthKeyOf(_month), delta: _monthDelta),
        selectedDay: _selectedDay,
        today: WorkspaceTime.dateOf(ref.watch(clockProvider).now()),
        days: calendarMarkerDays(visible,
            me: myMemberId, memberOf: (r) => r.memberId, dayOf: (r) => WorkspaceTime.dateOf(r.startsAt)),
        onSelect: _selectDay,
      );

  /// The selected day as a timeline or a list; [read] tells an empty day
  /// from a failed read (#1848).
  Widget _dayView(AppLocalizations l10n, {required List<Reservation> visible,
      required List<Reservation> dayReservations,
      required AsyncValue<List<Reservation>> read, required String? myMemberId}) {
    final names = ref.watch(memberNamesProvider).value ?? const {};
    final targets = ref.watch(targetNamesProvider).value ?? const {};
    return _timeline
                ? KeyedSubtree(
                    key: const ValueKey('calendar-timeline-view'),
                    child: DayTimeline(
                      day: _selectedDay,
                      reservations: visible,
                      everyone: _everyone,
                      myMemberId: myMemberId,
                      onReservationTap: _detailSheet,
                    ),
                  )
                : dayReservations.isEmpty
                ? KeyedSubtree(
                    key: const ValueKey('calendar-list-view'),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: KitMetrics.emptyStateTop),
                          // #1848 — a failed read is not an empty day.
                          child: read.hasError && !read.hasValue
                              ? ReadFailureBanner(key: const ValueKey('reserve-availability-unavailable'),
                                  error: read.error!,
                                  onRetry: () => ref.invalidate(
                                      reservationsForMonthProvider(monthKeyOf(_month))))
                              : EmptyState(
                                  icon: Icons.event_available_outlined,
                                  title: l10n.calendarNoReservations,
                                ),
                        ),
                      ],
                    ),
                  )
                : KeyedSubtree(
                    key: const ValueKey('calendar-list-view'),
                    child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.sm,
                    ),
                    itemCount: dayReservations.length,
                    itemBuilder: (context, index) {
                      final r = dayReservations[index];
                      return _ReservationCard(
                        key: ValueKey('calendar-reservation-card-$index'),
                        reservation: r,
                        seatLabel: r.spaceNameFrom(targets),
                        occupant: _everyone ? (names[r.memberId] ?? '') : '',
                        onTap: () => _detailSheet(r),
                        actions: r.memberId == myMemberId ? _cancelActions(r) : const <RowAction>[],
                      );
                    },
                    ),
                  );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final myMember = ref.watch(myMemberProvider).value;
    final monthKey = monthKeyOf(_month);
    final monthRead = ref.watch(reservationsForMonthProvider(monthKey));
    final reservations = monthRead.value ?? const <Reservation>[];
    final visible = _visible(reservations, myMember?.id);

    final dayReservations = visible
        .where((r) => _sameDay(WorkspaceTime.dateOf(r.startsAt), _selectedDay))
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

    // In landscape the month + controls move to a side panel so the day's
    // reservations fill the rest of the screen (and the month grid stops
    // being clipped to a couple of weeks under the header).
    final header = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // #606 — the calendar's contextual how-to; gated in the widget.
        // #611 — eased in/out at the call site instead of popping.
        const MotionReveal(child: HelpHint(HelpHintId.calendar)),
        const UnreadableRowsNotice(areas: [reservationsArea]), // #3884
        CalendarMonthNavigator(month: _month, onStep: _goToMonth),
        CalendarWhoseAndView(everyone: _everyone, timeline: _timeline, onWhose: _setWhose, onView: _setView),
        _monthCard(visible, myMember?.id),
        const SizedBox(height: AppSpacing.xs),
      ],
    );
    final content = RefreshIndicator(
            onRefresh: () async => invalidateBookingData(ref),
            // #209: cross-fade the list/timeline toggle. The two branches
            // carry distinct subtree keys so the switcher animates the
            // swap; empty vs. populated list share one key (no fade when
            // only the day's content changes).
            child: AnimatedSwitcher(
              duration: AppMotion.viewSwitchOf(context),
              child: _dayView(l10n, visible: visible, dayReservations: dayReservations,
                  read: monthRead, myMemberId: myMember?.id),
            ),
          );

    // #4795 -- at the desk (and on a phone held sideways, where the height is scarce) the month and its controls
    // stand in their own column beside the day; on a phone held upright they stand above it.
    return LayoutBuilder(
      builder: (context, constraints) {
        final sideways = phoneLandscape(constraints);
        if (sideways || ControlsBesideMetrics.fits(constraints)) {
          return ControlsBeside(id: 'calendar', sideways: sideways, controls: [header], content: content);
        }
        return Column(children: [header, Expanded(child: content)]);
      },
    );
  }
}

/// One reservation in the day list, as a modern rounded card: a colored
/// round leading badge (its icon reads series / checked-in / reserved),
/// the time range in prominent type, the seat/room and — in Everyone mode
/// — the occupant beneath. Tapping opens the detail sheet; own bookings
/// carry their [actions] in the kit's row menu (its button, a long press, a
/// right click, the context-menu key). The badge tint is a stable per-target color so
/// the same seat reads the same hue across days.
class _ReservationCard extends StatelessWidget {
  const _ReservationCard({
    super.key,
    required this.reservation,
    required this.seatLabel,
    required this.occupant,
    required this.onTap,
    required this.actions,
  });

  final Reservation reservation;
  final String seatLabel;
  final String occupant;
  final VoidCallback onTap;

  /// The row's menu; empty for someone else's booking, which has none.
  final List<RowAction> actions;

  /// A calm, on-brand palette; the target id picks a stable index so a
  /// given seat keeps its hue day to day.
  static const _palette = <Color>[
    Color(0xFFE07A5F), // terracotta (brand)
    Color(0xFF3D8A7D), // teal
    Color(0xFF5B7DB1), // slate blue
    Color(0xFFE0A458), // amber
    Color(0xFF9B6A9E), // mauve
    Color(0xFF6E9B5B), // sage
  ];

  Color get _badgeColor {
    final key = reservation.seatId ?? reservation.officeId ?? reservation.id;
    return _palette[key.hashCode.abs() % _palette.length];
  }

  IconData get _icon => reservation.seriesId != null
      ? Icons.repeat
      : reservation.status == ReservationStatus.checkedIn
          ? Icons.event_seat
          : Icons.schedule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final timeFormat = appFormatOf(context); // #1150
    final badge = _badgeColor;
    final start =
        timeFormat.time(reservation.startsAt);
    final end = timeFormat.time(reservation.endsAt);
    final timeRange = '$start – $end';
    final location =
        occupant.isEmpty ? seatLabel : '$seatLabel · $occupant';
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          timeRange,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          location,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );

    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screenGutter,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        borderRadius: AppRadius.lgAll,
        boxShadow: AppElevation.low(theme.brightness),
      ),
      child: Material(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: AppRadius.lgAll,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('calendar-reservation-actions-2'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Container(
                  width: KitMetrics.tile,
                  height: KitMetrics.tile,
                  decoration: BoxDecoration(
                    color: badge.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_icon, size: 20, color: badge),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: actions.isEmpty
                      ? texts
                      : RowMenu(
                          keyPrefix: 'calendar',
                          buttonKey: const ValueKey('calendar-reservation-actions'),
                          tooltip: l10n.calendarReservationActions,
                          fullTarget: true,
                          actions: actions,
                          child: texts,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
