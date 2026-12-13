// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/calendar/calendar_item.dart';
import '../../../../core/calendar/calendar_projects.dart';
import '../../../../core/help/help_hint.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/week_start.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/ui/app_date_picker.dart';
import '../../../../core/ui/app_frame.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/calendar/calendar_kind_chips.dart';
import '../../../../core/ui/calendar/calendar_month_grid.dart' show CalendarLegend;
import '../../../../core/ui/calendar/calendar_view.dart';
import '../../../../core/ui/calendar/calendar_view_bar.dart';
import '../../../../core/ui/controls_feed_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/presentation/widgets/calendar_decisions.dart';
import '../../../task_recorder/application/booking_observation.dart'
    show dateRelation;
import '../../../task_recorder/application/calendar_observation.dart';
import '../../../task_recorder/domain/action_registry.dart';
import '../../../task_recorder/presentation/recorder_seam.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/presentation/screens/inbox_screen.dart' show InboxFace;
import '../../../workspace/providers/workspace_providers.dart';
import '../../providers/calendar_providers.dart';
import '../../providers/calendar_view_request.dart';
import '../widgets/calendar_feed.dart';
import 'calendar_hub/calendar_day_picker.dart';
import 'calendar_hub/calendar_hub_projects.dart';
import 'calendar_hub/calendar_hub_rules.dart';
import 'calendar_hub/calendar_item_open.dart';
import 'calendar_hub/calendar_member_picker.dart';
import 'calendar_hub/calendar_plain_selector.dart';
import 'calendar_hub/calendar_step_bar.dart';

/// THE CALENDAR HUB (#718): the dated view of everything.
///
/// THE CALENDAR IS A SELECTOR, NOT A STAGE. The date is picked and the screen is the FEED: one list, grouped by
/// day, every dated fact the member may see, filtered by kind, each row opening its source.
///
/// #818 — three ways to pick: the AGENDA (from today forward, the next thirty days — the question most people
/// bring), the WEEK (a strip of seven pills with markers and counts) and the MONTH (a compact grid with markers,
/// today ringed, closed days muted). The arrows step by the view, Today jumps back, and the feed names its days
/// relatively. With `calendarViews` off the hub keeps the plain day/range selector.
///
/// WHOSE. Your own by default. A member with the finance or member permission can switch to another member and sees
/// exactly what the server allows for THAT member; a kind the server declines comes back LOCKED and is shown as
/// such (#719).
class CalendarHubScreen extends ConsumerStatefulWidget {
  const CalendarHubScreen({super.key, this.deskAlerts, this.deskDay, this.onDeskDay, this.agendaFor, this.projects});

  /// The day's resource agenda, given by the app: the calendar does not import it.
  final Widget Function(DateTime day)? agendaFor;

  /// #5012 — the projects' dated work, given by the app: shown in its own section of each day.
  final CalendarProjects? projects;

  final DateTime? deskDay;
  final ValueChanged<DateTime>? onDeskDay;

  /// #4056 — at the desk, whose own header chooses the view and takes a
  /// request for the alerts: whether they are shown (no view bar here).
  final bool? deskAlerts;

  @override
  ConsumerState<CalendarHubScreen> createState() => _CalendarHubScreenState();
}

class _CalendarHubScreenState extends ConsumerState<CalendarHubScreen> with CalendarItemOpening {
  // ── the plain selector (flag off) ─────────────────────────────────
  late DateTime _from;
  late DateTime _to;
  bool _range = false;

  // ── the views (flag on, #818) ─────────────────────────────────────
  late CalendarSelection _selection;

  Set<CalendarKind>? _kinds;
  String? _memberId;
  VoidCallback? _stopMember;
  VoidCallback? _stopView;

  /// The calendar is also where alerts and events live: this view shows the
  /// workspace's alert feed (what used to be the Alerts destination).
  bool _alerts = false;

  DateTime get _today => WorkspaceTime.dateOf(ref.read(clockProvider).now());

  @override
  void initState() {
    super.initState();
    final today = widget.deskDay ?? _today;
    _from = today;
    _to = today;
    _selection = CalendarSelection(view: CalendarView.agenda, anchor: today, firstWeekday: weekStartOf(ref.read(appFormatProvider)));
    ref.listenManual(appFormatProvider, (_, f) => _selection = _selection.withFirstWeekday(weekStartOf(f)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // #3065, #4848 — the address' view, on a reload, a link or an address changed while the hub stays built; at
      // the desk its own header reads it.
      if (widget.deskAlerts == null) _stopView = listenForAddressed(context, hubViewOfAddress, _showAddressed);
      _stopMember = listenForAddressed(context, memberOfAddress, (id) => _whose(id, {CalendarKind.reservation})); // #4069 — "All bookings"
    });
  }

  @override
  void didUpdateWidget(CalendarHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.deskDay != oldWidget.deskDay && widget.deskDay != null) {
      _selection = _selection.withAnchor(widget.deskDay!);
    }
  }

  @override
  void dispose() { _stopMember?.call(); _stopView?.call(); super.dispose(); }

  void _showAddressed(HubAddressView asked) => _show(alerts: asked.alerts, view: asked.view);

  /// The Alerts view, or the calendar on [view] (null keeps the one on screen).
  void _show({required bool alerts, CalendarView? view}) => setState(() {
        _alerts = alerts;
        if (view != null) _selection = _selection.withView(view);
      });

  /// Whose bookings and which kinds the calendar shows.
  void _whose(String? memberId, Set<CalendarKind>? kinds) => setState(() { _memberId = memberId; _kinds = kinds; });

  bool _on(WorkspaceFeature f) => ref.watch(enabledFeaturesSyncProvider).contains(f);

  bool get _viewsOn => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.calendarViews);

  /// #843 — decisions on the timeline. Off, the chip is gone and the query never asks for the kind, so the server sends none.
  bool get _validationsOn => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.calendarValidations);

  /// The kinds to ask for: null means "everything the workspace offers",
  /// which is not the same as everything the server knows.
  Set<CalendarKind>? get _askedKinds => askedCalendarKinds(_kinds, validations: _validationsOn);

  /// Half-open UTC bounds of the plain selection, anchored in the
  /// workspace clock like every booking window (#490).
  CalendarQuery get _plainQuery => CalendarQuery(
        from: WorkspaceTime.at(_from.year, _from.month, _from.day).toUtc(),
        to: WorkspaceTime.at(_to.year, _to.month, _to.day + 1).toUtc(),
        kinds: _askedKinds,
        memberId: _memberId,
      );

  /// The views' query: the agenda's thirty days, the whole week, or the
  /// WHOLE month (one fetch feeds both the markers and the selected day).
  CalendarQuery get _viewQuery {
    final s = _selection;
    final bounds = s.view == CalendarView.month
        ? s.utcBounds(from: s.monthStart, to: s.monthEnd)
        : s.utcBounds();
    return CalendarQuery(
      from: bounds.from,
      to: bounds.to,
      kinds: _askedKinds,
      memberId: _memberId,
    );
  }

  Future<void> _pickDay() async {
    final picked = await showAppDatePicker(
      context: context,
      initialDate: _from,
      firstDate: DateTime(_from.year - 3), lastDate: DateTime(_from.year + 3),
    );
    if (picked != null) setState(() => _from = _to = picked);
    if (picked != null) _recordDay(picked); // #1881 B
  }

  // #1881 B — the task recorder: a day's distance from today, never it.
  void _recordDay(DateTime day) => recordTaskStep(ref,
      RecorderActions.calendarSelectDay,
      payload: {'date_relation': dateRelation(day, _today)});

  Future<void> _pickRange() async {
    final picked = await showAppDateRangePicker(
      context: context,
      initialDateRange: DateTimeRange(start: _from, end: _to),
      firstDate: DateTime(_from.year - 3), lastDate: DateTime(_from.year + 3),
    );
    if (picked != null) {
      setState(() {
        _from = picked.start;
        _to = picked.end;
      });
      _recordDay(picked.start);
    }
  }

  void _shift(int days) => _move(calendarDirection(days), () {
        final next = shiftedCalendarRange(_from, _to, days);
        _from = next.from;
        _to = next.to;
      });

  Future<void> _jump() async {
    final anchor = _selection.anchor;
    final picked = await showAppDatePicker(
      context: context,
      initialDate: anchor,
      firstDate: DateTime(anchor.year - 3), lastDate: DateTime(anchor.year + 3),
    );
    if (picked != null) {
      setState(() => _selection = _selection.withAnchor(picked));
      _recordDay(picked);
      widget.onDeskDay?.call(picked);
    }
  }

  /// The bell, /events and a tapped alert ask for the Alerts view; #4056 —
  /// at the desk its own header takes the request.
  void _listenForAlerts() {
    if (widget.deskAlerts != null) return;
    ref.listen(calendarAlertsRequestProvider, (_, asked) { if (asked) _takeAlertsRequest(); });
    // A request made before this hub was built (the redirect of /events).
    if (ref.read(calendarAlertsRequestProvider)) _takeAlertsRequest();
  }

  /// The phone's view bar; #4056 — none at the desk, whose header chooses.
  CalendarViewBar? _viewBar(bool alertsOffered) => widget.deskAlerts != null ? null : CalendarViewBar(
      view: _selection.view, alertsAvailable: alertsOffered, alertsSelected: _alerts && alertsOffered,
      alertsCount: pendingAlertCount(ref),
      onAlerts: () { recordTaskStep(ref, RecorderActions.calendarSwitchView, payload: {'view_mode': 'alerts'}); _show(alerts: true); },
      onView: (CalendarView v) { recordTaskStep(ref, RecorderActions.calendarSwitchView, payload: {'view_mode': v.name}); // #1881 B
        _show(alerts: false, view: v); },
      onToday: () => _move('today', () => _selection = _selection.withAnchor(_today)));

  /// #4055 — on a phone, where the calendar holds the alerts, the decisions are one row that opens them.
  CalendarDecisions _decisions(bool alertsOffered) => CalendarDecisions(openAlerts: widget.deskAlerts == null && alertsOffered ? () => ref.read(calendarAlertsRequestProvider.notifier).request() : null);

  /// Off the build frame: the request is a provider, the view a setState.
  void _takeAlertsRequest() => Future.microtask(() {
        if (!mounted) return;
        ref.read(calendarAlertsRequestProvider.notifier).consume();
        _show(alerts: true);
      });

  void _move(String direction, VoidCallback change) {
    recordTaskStep(ref, RecorderActions.calendarMove,
        payload: {'direction': direction}); // #1881 B
    setState(change);
  }

  /// Every row leads somewhere (#718): the reservation sheet, the
  /// conversation, the alert, the invoice, the month on the Money tab.
  Future<void> _open(CalendarItem item) async {
    final opened = calendarOpenedKind(item); // #1881 B
    if (opened != null) {
      recordTaskStep(ref, RecorderActions.calendarOpenItem,
          payload: {'item_kind': opened});
    }
    await openCalendarItem(item,
        showAlerts: () => _show(alerts: true),
        country: () => ref.read(currentWorkspaceProvider).value?.countryCode ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final names = ref.watch(memberNamesProvider).value ?? const {};
    final me = ref.watch(myMemberProvider).value;
    final permissions = ref.watch(myPermissionsProvider);
    // Looking at OTHER members is a permission, not a role: finances or member administration. The
    // server re-checks per kind anyway.
    final mayPickMember =
        permissions.contains(WorkspacePermission.viewFinances) ||
            permissions.contains(WorkspacePermission.manageMembers);
    final viewsOn = _viewsOn;
    _listenForAlerts();
    final alertsOffered = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.eventsTab);
    final query = viewsOn ? _viewQuery : _plainQuery;
    final page = ref.watch(calendarItemsProvider(query));
    final projects = hubProjects(ref, widget.projects, query, kinds: _kinds, memberId: _memberId);
    final projectsFailed = projects.error == null ? null
        : ReadFailureBanner(error: projects.error!, onRetry: () => widget.projects?.retry(ref));

    final mine = onlyMyBookings(_memberId, _kinds);
    final chips = CalendarKindChips(
      kinds: _kinds,
      myBookings: mine,
      onMyBookings: () => _whose(null, mine ? null : {CalendarKind.reservation}),
      onReset: () => _whose(null, null),
      // #843 — a workspace that does not want decisions on its timeline is not offered the chip
      // either.
      offered: [
        for (final kind in CalendarKind.values)
          if (calendarKindOffered(kind, validations: _validationsOn, sessions: _on(WorkspaceFeature.sessions),
              projects: widget.projects?.offered(ref) ?? false)) kind,
      ],
      onKinds: (next) {
        final change = calendarKindChange(_kinds, next); // #1881 B
        if (change != null) {
          recordTaskStep(ref, RecorderActions.calendarFilterKind,
              target: change.target, payload: {'switch_to': change.switchTo});
        }
        setState(() => _kinds = next);
      },
      memberLabel: !mayPickMember
          ? null
          : _memberId == null
              ? (l10n.calendarMemberMe)
              : (names[_memberId] ?? ''),
      onPickMember: () => _pickMember(names, me?.id),
    );
    final feed = switch (page) {
      AsyncData(:final value) => viewsOn
          ? _viewFeed(context, value, names, projects.items)
          : CalendarFeed(
              page: value,
              projects: projects.items,
              names: names,
              onOpen: _open,
              onRefresh: () async => ref.invalidate(calendarItemsProvider),
            ),
      // #4017 — what failed is said, with Retry; the rest of the page stays.
      AsyncError(:final error) => Center(child: ReadFailureBanner(
          error: error, onRetry: () => ref.invalidate(calendarItemsProvider))),
      _ => const LoadingView(),
    };

    if (!viewsOn) {
      return Scaffold(
        body: ControlsFeedBody(feed: feed, controls: [
          const HelpHint(HelpHintId.calendar),
          _decisions(alertsOffered), // #1306, #4055
          ?projectsFailed,
          Wrap(children: [?widget.agendaFor?.call(_from)]),
          _plainSelector(),
          chips,
        ]),
      );
    }
    final viewBar = _viewBar(alertsOffered);
    final alerts = widget.deskAlerts ?? _alerts;
    final selector = Column(mainAxisSize: MainAxisSize.min, children: [
      ?viewBar,
      Wrap(children: [?widget.agendaFor?.call(_selection.anchor)]),
      CalendarStepBar(label: _stepLabel(l10n), onStep: _step, onJump: _jump),
      if (_selection.view != CalendarView.agenda) ...[
        CalendarDayPicker(selection: _selection, page: page.value == null ? null : withCalendarProjects(page.value!, projects.items), today: _today, isDayOpen: _isDayOpen, onSelect: _selectDay, dayOf: WorkspaceTime.dateOf),
        const CalendarLegend(),
      ],
    ]);
    if (alerts && alertsOffered) {
      // The Alerts view: the switcher stays, the alert feed fills the rest.
      return Scaffold(
        body: Column(children: [
          ?viewBar,
          const Expanded(child: InboxFace(key: ValueKey('calendar-alerts-view'))),
        ]),
      );
    }
    return Scaffold(
      body: LayoutBuilder(builder: (context, constraints) {
        // #1183 — the split used to be for the views that carry a picker. Sideways, the AGENDA
        // needed it most: the view bar, the step bar and the filter chips are fixed rows, and on a
        // 360 dp-tall screen they left the feed four pixels less than it needed — a `RenderFlex
        // overflowed by 4.0 pixels` that nothing on screen explained. In the side panel those rows
        // scroll on their own and the feed gets the whole height.
        final landscape = phoneLandscape(constraints);
        if (landscape) {
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: (constraints.maxWidth * 0.42).clamp(300.0, 460.0),
              child: SingleChildScrollView(
                child: Column(children: [
                  const HelpHint(HelpHintId.calendar),
          _decisions(alertsOffered), // #1306, #4055
                  ?projectsFailed,
                  selector,
                  chips,
                ]),
              ),
            ),
            const VerticalDivider(key: ValueKey('split-divider'), width: 1),
            Expanded(child: feed),
          ]);
        }
        return ControlsFeedBody(feed: feed, controls: [
          const HelpHint(HelpHintId.calendar),
          _decisions(alertsOffered), // #1306, #4055
          ?projectsFailed,
          selector,
          chips,
        ]);
      }),
    );
  }

  // ── flag OFF: the plain selector ───────────────────────────────────
  Widget _plainSelector() => CalendarPlainSelector(
        dates: (from: _from, to: _to),
        range: _range,
        onShift: _shift,
        onPick: _range ? _pickRange : _pickDay,
        onRange: (range) {
          recordTaskStep(ref, RecorderActions.calendarSwitchView,
              payload: {'view_mode': range ? 'range' : 'day'});
          setState(() {
            _range = range;
            if (!_range) _to = _from;
          });
        },
      );

  /// The step bar's label of what is on screen: "Next 30 days · 2 Sep", "1 – 7 Sep", "September 2026".
  String _stepLabel(AppLocalizations l10n) {
    final format = ref.watch(appFormatProvider);
    final s = _selection;
    return switch (s.view) {
      CalendarView.agenda =>
        '${l10n.calendarAgendaRange(calendarAgendaDays)}'
            ' · ${format.shortDate(WorkspaceTime.at(s.anchor.year, s.anchor.month, s.anchor.day, 12))}',
      CalendarView.week => () {
          final end = DateTime(s.weekStart.year, s.weekStart.month, s.weekStart.day + 6);
          return '${format.shortDate(WorkspaceTime.at(s.weekStart.year, s.weekStart.month, s.weekStart.day, 12))}'
              ' – ${format.shortDate(WorkspaceTime.at(end.year, end.month, end.day, 12))}';
        }(),
      CalendarView.month => format.dates(DateShape.monthYear).format(s.anchor),
    };
  }

  /// The step bar's arrows: one view back or forward.
  void _step(int by) {
    _move(by < 0 ? 'previous' : 'next', () => _selection = _selection.shifted(by));
    widget.onDeskDay?.call(_selection.anchor);
  }

  bool Function(DateTime day)? get _isDayOpen {
    final weekdays = ref.watch(openWeekdaysProvider).value;
    final closures = ref.watch(closureDaysProvider).value;
    if (weekdays == null || closures == null) return null;
    return (day) =>
        weekdays.contains(day.weekday) &&
        !closures.any((c) =>
            c.day.year == day.year &&
            c.day.month == day.month &&
            c.day.day == day.day);
  }

  /// A day picked on the month grid or the week strip.
  void _selectDay(DateTime day) {
    setState(() => _selection = _selection.withAnchor(day));
    _recordDay(day);
  }

  /// The feed the view serves: the whole agenda or week, or the one
  /// selected day of the month (from the month's page).
  Widget _viewFeed(BuildContext context, CalendarPage page, Map<String, String> names, List<CalendarItem> projects) {
    final l10n = context.l10n;
    final s = _selection;
    final empty = switch (s.view) {
      CalendarView.agenda => l10n.calendarAgendaEmpty(calendarAgendaDays),
      CalendarView.week => l10n.calendarWeekEmpty,
      CalendarView.month => l10n.calendarDayEmpty,
    };
    // The agenda and the week list only the days that carry something (or are closed); the month's
    // single day always shows its header.
    return CalendarFeed(
      page: calendarFeedPage(s, page, WorkspaceTime.dateOf),
      projects: calendarFeedPage(s, withCalendarProjects(CalendarPage.empty, projects), WorkspaceTime.dateOf).items,
      names: names,
      onOpen: _open,
      onRefresh: () async => ref.invalidate(calendarItemsProvider),
      view: s.view,
      today: _today,
      days: calendarFeedDays(s),
      closures: ref.watch(closureDaysProvider).value ?? const [],
      openWeekdays: ref.watch(openWeekdaysProvider).value,
      relative: true,
      coloured: true,
      emptyTitle: empty,
    );
  }

  // ── the filters ────────────────────────────────────────────────────
  Future<void> _pickMember(Map<String, String> names, String? myId) async {
    final picked = await pickCalendarMember(context, names, myId);
    if (picked == null) return;
    recordTaskStep(ref, RecorderActions.calendarChooseWhose, payload: {
      'calendar_of': picked == myId ? 'mine' : 'someone_else',
    }); // #1881 B
    _whose(picked == myId ? null : picked, _kinds);
  }
}
