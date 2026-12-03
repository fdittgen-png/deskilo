// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_hint.dart';
import '../../../../core/i18n/app_format.dart';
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
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/motion.dart';
import '../../../../core/ui/view_toggle.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/providers/event_providers.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../../../reservations/domain/reservation.dart';
import '../../../reservations/presentation/widgets/reservation_detail_sheet.dart';
import '../../../reservations/providers/reservation_providers.dart';
import '../../../task_recorder/application/booking_observation.dart';
import '../../../task_recorder/application/calendar_observation.dart';
import '../../../task_recorder/domain/action_registry.dart';
import '../../../task_recorder/presentation/recorder_seam.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../widgets/day_timeline.dart';
import '../widgets/month_day_picker.dart';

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
        _month = DateTime(_month.year, _month.month + delta);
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
  /// the row's trailing menu ([_cancelMenu]).
  Future<void> _detailSheet(Reservation reservation) =>
      showReservationDetail(context, ref, reservation);

  Future<void> _cancelMenu(Reservation reservation) async {
    final l10n = context.l10n;
    final choice = await showAppSheet<_CancelScope>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('calendar-plan-cancel-reservation-button'),
              leading: const Icon(Icons.cancel_outlined),
              title: Text(
                reservation.seriesId == null
                    ? (l10n.planCancelReservationButton)
                    : (l10n.calendarCancelOccurrence),
              ),
              onTap: () => Navigator.of(context).pop(_CancelScope.single),
            ),
            if (reservation.seriesId != null)
              ListTile(
                key: const ValueKey('calendar-cancel-following'),
                leading: const Icon(Icons.fast_forward_outlined),
                title: Text(
                  l10n.calendarCancelFollowing,
                ),
                onTap: () => Navigator.of(context).pop(_CancelScope.following),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
    if (choice == null) return;
    final repo = ref.read(reservationRepositoryProvider);
    // #1881 B — the task recorder: the attempt before, its result after.
    final attempt = recordTaskAttempt(
        ref, RecorderActions.calendarCancelReservation,
        payload: {'repeat': choice.repeat});
    try {
      if (choice == _CancelScope.single) {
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
  }

  Widget _monthNavigator(AppLocalizations l10n) => Padding(
          padding: AppSpacing.smH,
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('calendar-previous-month'),
                icon: const Icon(Icons.chevron_left),
                tooltip: l10n.calendarPreviousMonth,
                onPressed: () => _goToMonth(-1),
              ),
              Expanded(
                child: Text(
                  appFormatOf(context).dates(DateShape.monthYear).format(_month),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                key: const ValueKey('calendar-next-month'),
                icon: const Icon(Icons.chevron_right),
                tooltip: l10n.calendarNextMonth,
                onPressed: () => _goToMonth(1),
              ),
            ],
          ),
        );

  Widget _whoseAndView(AppLocalizations l10n) => Padding(
          padding: AppSpacing.lgH,
          child: Row(
            children: [
              Expanded(
                child: SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(l10n.calendarMineTab),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(l10n.calendarEveryoneTab),
                    ),
                  ],
                  selected: {_everyone},
                  onSelectionChanged: (selection) {
                    recordTaskStep(ref, RecorderActions.calendarChooseWhose,
                        payload: {
                          'calendar_of':
                              selection.first ? 'everyone' : 'mine',
                        }); // #1881 B
                    setState(() => _everyone = selection.first);
                  },
                ),
              ),
              // #187: list vs. timeline for the selected-day area — the
              // shared toggle idiom at full 48dp tap height (#211).
              ViewToggle<bool>(
                key: const ValueKey('calendar-view-switch'),
                options: [
                  ViewToggleOption(
                    value: false,
                    icon: Icons.view_list_outlined,
                    tooltip: l10n.calendarListView,
                  ),
                  ViewToggleOption(
                    value: true,
                    icon: Icons.view_timeline_outlined,
                    tooltip: l10n.calendarTimelineView,
                  ),
                ],
                selected: _timeline,
                onChanged: (timeline) {
                  recordTaskStep(ref, RecorderActions.calendarSwitchView,
                      payload: {'view_mode': timeline ? 'timeline' : 'list'});
                  setState(() => _timeline = timeline);
                },
              ),
            ],
          ),
        );

  /// The month sits on a soft rounded card — a calmer, more modern
  /// surface than a bare grid on the scaffold; [visible] marks its days.
  Widget _monthCard(List<Reservation> visible, String? myMemberId) => Container(
          margin: const EdgeInsets.fromLTRB(
            AppSpacing.screenGutter,
            AppSpacing.xs,
            AppSpacing.screenGutter,
            AppSpacing.sm,
          ),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: AppRadius.xlAll,
            boxShadow: AppElevation.low(Theme.of(context).brightness),
          ),
          // The slide must not paint outside the rounded card (#611).
          clipBehavior: Clip.antiAlias,
          // #611 — month navigation slides horizontally in the sense of
          // travel: "next" enters from the right, "previous" from the
          // left; the outgoing month leaves through the opposite edge.
          child: AnimatedSwitcher(
            duration: motionDuration(context, MotionTokens.emphasized),
            switchInCurve: MotionTokens.enter,
            switchOutCurve: MotionTokens.ease,
            transitionBuilder: (child, animation) {
              final incoming = child.key ==
                  ValueKey<String>('month-${monthKeyOf(_month)}');
              // The outgoing grid reverses toward its own begin offset,
              // so mirroring it sends old and new the same way.
              final dx = (_monthDelta >= 0 ? 0.25 : -0.25) *
                  (incoming ? 1 : -1);
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: Offset(dx, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: KeyedSubtree(
              key: ValueKey<String>('month-${monthKeyOf(_month)}'),
              child: MonthDayPicker(
            month: _month,
            selectedDay: _selectedDay,
            today: WorkspaceTime.dateOf(ref.watch(clockProvider).now()),
            // Mine vs others' markers (field request): a day with any of
            // MY bookings carries a red dot, a day with other members'
            // a blue one — a day with BOTH shows both dots side by side.
            myDays: {
              for (final r in visible)
                if (r.memberId == myMemberId)
                  WorkspaceTime.dateOf(r.startsAt),
            },
            otherDays: {
              for (final r in visible)
                if (r.memberId != myMemberId)
                  WorkspaceTime.dateOf(r.startsAt),
            },
            onSelect: (day) {
              recordTaskStep(ref, RecorderActions.calendarSelectDay, payload: {
                'date_relation': dateRelation(
                    day, WorkspaceTime.dateOf(ref.read(clockProvider).now())),
              }); // #1881 B
              setState(() => _selectedDay = day);
            },
              ),
            ),
          ),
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
                          padding: const EdgeInsets.only(top: 48),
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
                        own: r.memberId == myMemberId,
                        onTap: () => _detailSheet(r),
                        onActions: () => _cancelMenu(r),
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
        _monthNavigator(l10n),
        _whoseAndView(l10n),
        _monthCard(visible, myMember?.id),
        const SizedBox(height: AppSpacing.xs),
      ],
    );
    final content = Expanded(
          child: RefreshIndicator(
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
          ),
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (phoneLandscape(constraints)) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: (constraints.maxWidth * 0.42).clamp(300.0, 520.0),
                child: SingleChildScrollView(child: header),
              ),
              const VerticalDivider(key: ValueKey('split-divider'), width: 1),
              content,
            ],
          );
        }
        return Column(children: [header, content]);
      },
    );
  }
}

/// One reservation in the day list, as a modern rounded card: a colored
/// round leading badge (its icon reads series / checked-in / reserved),
/// the time range in prominent type, the seat/room and — in Everyone mode
/// — the occupant beneath. Tapping opens the detail sheet; own bookings
/// carry the actions menu. The badge tint is a stable per-target color so
/// the same seat reads the same hue across days.
class _ReservationCard extends StatelessWidget {
  const _ReservationCard({
    super.key,
    required this.reservation,
    required this.seatLabel,
    required this.occupant,
    required this.own,
    required this.onTap,
    required this.onActions,
  });

  final Reservation reservation;
  final String seatLabel;
  final String occupant;
  final bool own;
  final VoidCallback onTap;
  final VoidCallback onActions;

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
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: badge.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_icon, size: 20, color: badge),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        timeRange,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        location,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (own)
                  IconButton(
                    key: const ValueKey('calendar-reservation-actions'),
                    icon: const Icon(Icons.more_vert),
                    tooltip: l10n.calendarReservationActions,
                    onPressed: onActions,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What a cancel reaches: this occurrence, or it and the following ones of its series; [repeat] is the recorder's word.
enum _CancelScope {
  single('once'),
  following('series');

  const _CancelScope(this.repeat);
  final String repeat;
}
