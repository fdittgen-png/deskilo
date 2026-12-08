// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/calendar/calendar_item.dart';
import '../../../../core/help/help_hint.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/week_start.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/ui/app_date_picker.dart';
import '../../../../core/ui/app_frame.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/calendar/calendar_kind_chips.dart';
import '../../../../core/ui/calendar/calendar_month_grid.dart';
import '../../../../core/ui/calendar/calendar_view.dart';
import '../../../../core/ui/calendar/calendar_view_bar.dart';
import '../../../../core/ui/calendar/calendar_week_strip.dart';
import '../../../../core/ui/controls_feed_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/presentation/widgets/calendar_decisions.dart';
import '../../../money/domain/money_face.dart';
import '../../../money/presentation/invoice_actions.dart' show workspaceIsEu;
import '../../../money/presentation/widgets/invoice_detail_sheet.dart';
import '../../../money/providers/money_face_controller.dart';
import '../../../money/providers/money_focus_controller.dart';
import '../../../money/providers/money_providers.dart';
import '../../../task_recorder/application/booking_observation.dart'
    show dateRelation;
import '../../../task_recorder/application/calendar_observation.dart';
import '../../../task_recorder/domain/action_registry.dart';
import '../../../task_recorder/presentation/recorder_seam.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/presentation/screens/inbox_screen.dart' show InboxFace;
import '../../../workspace/presentation/widgets/conversation_avatar.dart';
import '../../../workspace/presentation/widgets/conversation_thread.dart';
import '../../../workspace/presentation/widgets/note_record_open.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../providers/calendar_providers.dart';
import '../../providers/calendar_view_request.dart';
import '../widgets/calendar_feed.dart';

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
  const CalendarHubScreen({super.key, this.deskAlerts});

  /// #4056 — at the desk, whose own header chooses the view and takes a
  /// request for the alerts: whether they are shown (no view bar here).
  final bool? deskAlerts;

  @override
  ConsumerState<CalendarHubScreen> createState() => _CalendarHubScreenState();
}

class _CalendarHubScreenState extends ConsumerState<CalendarHubScreen> {
  // ── the plain selector (flag off) ─────────────────────────────────
  late DateTime _from;
  late DateTime _to;
  bool _range = false;

  // ── the views (flag on, #818) ─────────────────────────────────────
  late CalendarSelection _selection;

  Set<CalendarKind>? _kinds;
  String? _memberId;
  VoidCallback? _stopMember;

  /// The calendar is also where alerts and events live: this view shows the
  /// workspace's alert feed (what used to be the Alerts destination).
  bool _alerts = false;

  DateTime get _today => WorkspaceTime.dateOf(ref.read(clockProvider).now());

  @override
  void initState() {
    super.initState();
    final today = _today;
    _from = today;
    _to = today;
    _selection = CalendarSelection(view: CalendarView.agenda, anchor: today, firstWeekday: weekStartOf(ref.read(appFormatProvider)));
    ref.listenManual(appFormatProvider, (_, f) => _selection = _selection.withFirstWeekday(weekStartOf(f)));
    // #3065 — /calendar?view=alerts opens the alerts on reload or a link.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return; requestAlertsIfAddressAsks(context, ref);
      _stopMember = listenForAddressedMember(context, (id) => _whose(id, {CalendarKind.reservation})); // #4069 — "All bookings"
    });
  }

  @override
  void dispose() { _stopMember?.call(); super.dispose(); }

  /// Whose bookings and which kinds the calendar shows.
  void _whose(String? memberId, Set<CalendarKind>? kinds) => setState(() { _memberId = memberId; _kinds = kinds; });

  bool _on(WorkspaceFeature f) => ref.watch(enabledFeaturesSyncProvider).contains(f);

  bool get _viewsOn => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.calendarViews);

  /// #843 — decisions on the timeline. Off, the chip is gone and the query never asks for the kind, so the server sends none.
  bool get _validationsOn => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.calendarValidations);

  /// The kinds to ask for: null means "everything the workspace offers",
  /// which is not the same as everything the server knows.
  Set<CalendarKind>? get _askedKinds {
    if (_kinds != null) return _kinds;
    if (_validationsOn) return null;
    return CalendarKind.values.toSet()..remove(CalendarKind.validation);
  }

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
        final span = _to.difference(_from).inDays + 1;
        _from = _from.add(Duration(days: days * span));
        _to = _to.add(Duration(days: days * span));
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
      onAlerts: () { recordTaskStep(ref, RecorderActions.calendarSwitchView, payload: {'view_mode': 'alerts'}); setState(() => _alerts = true); },
      onView: (CalendarView v) { recordTaskStep(ref, RecorderActions.calendarSwitchView, payload: {'view_mode': v.name}); // #1881 B
        setState(() { _alerts = false; _selection = _selection.withView(v); }); },
      onToday: () => _move('today', () => _selection = _selection.withAnchor(_today)));

  /// #4055 — on a phone, where the calendar holds the alerts, the decisions are one row that opens them.
  CalendarDecisions _decisions(bool alertsOffered) => CalendarDecisions(openAlerts: widget.deskAlerts == null && alertsOffered ? () => ref.read(calendarAlertsRequestProvider.notifier).request() : null);

  /// Off the build frame: the request is a provider, the view a setState.
  void _takeAlertsRequest() => Future.microtask(() {
        if (!mounted) return;
        ref.read(calendarAlertsRequestProvider.notifier).consume();
        setState(() => _alerts = true);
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
    switch (item.link) {
      case ReservationLink(:final id):
        unawaited(context.push('/res/$id'));
      case ConversationLink(:final id):
        await showConversationThread(context, ref, conversationId: id);
      case EventLink(:final id):
        // #843 — a validation row promised a decision, so it opens the trail, not the feed the
        // alert lives in.
        if (item.kind == CalendarKind.validation) {
          await showValidationTrailSheet(context, eventId: id);
          return;
        }
        // Alerts live in this calendar now: show them here.
        setState(() => _alerts = true);
      case SessionLink(:final staff): // #3636 the timetable for who runs the class, else the classes
        unawaited(context.push(staff ? Routes.sessionTimetable : Routes.sessionBooking));
      case LedgerLink(:final period):
        // #720 — a payment lands on the Payments face of that month.
        ref.read(moneyFaceControllerProvider.notifier).show(MoneyFace.payments);
        ref.read(moneyFocusControllerProvider.notifier).setPeriod(period);
        context.go('/money');
      case InvoiceLink(:final id):
        final invoices = await ref.read(invoicesProvider.future);
        final invoice = invoices.where((i) => i.id == id).firstOrNull;
        if (invoice == null || !mounted) return;
        final matches = ref.read(invoiceMatchesProvider).value ?? const {};
        final country =
            ref.read(currentWorkspaceProvider).value?.countryCode ?? '';
        await showInvoiceDetailSheet(
          context,
          ref: ref,
          view: InvoiceDetailView(
            invoice: invoice,
            match: matches[invoice.id],
            canIssue: mayIssueInvoices(ref),
            isEu: workspaceIsEu(ref, country),
          ),
        );
      case null:
        break;
    }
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
    final page = ref.watch(calendarItemsProvider(viewsOn ? _viewQuery : _plainQuery));

    final mine = _memberId == null && _kinds?.length == 1 && _kinds!.contains(CalendarKind.reservation);
    final chips = CalendarKindChips(
      kinds: _kinds,
      myBookings: mine,
      onMyBookings: () => _whose(null, mine ? null : {CalendarKind.reservation}),
      onReset: () => _whose(null, null),
      // #843 — a workspace that does not want decisions on its timeline is not offered the chip
      // either.
      offered: [
        for (final kind in CalendarKind.values)
          if (calendarKindOffered(kind, validations: _validationsOn, sessions: _on(WorkspaceFeature.sessions))) kind,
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
          ? _viewFeed(context, value, names)
          : CalendarFeed(
              page: value,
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
          _plainSelector(l10n),
          chips,
        ]),
      );
    }
    final viewBar = _viewBar(alertsOffered);
    final alerts = widget.deskAlerts ?? _alerts;
    final selector = Column(mainAxisSize: MainAxisSize.min, children: [
      ?viewBar,
      _stepBar(l10n),
      if (_selection.view != CalendarView.agenda) ...[
        _picker(page.value),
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
          selector,
          chips,
        ]);
      }),
    );
  }

  // ── flag OFF: the plain selector ───────────────────────────────────
  Widget _plainSelector(AppLocalizations l10n) {
    final format = ref.watch(appFormatProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: Row(children: [
        IconButton(
          key: const ValueKey('calendar-prev'),
          tooltip: l10n.calendarPrevious,
          icon: const Icon(Icons.chevron_left),
          onPressed: () => _shift(-1),
        ),
        Expanded(
          child: TextButton(
            key: const ValueKey('calendar-date-button'),
            onPressed: _range ? _pickRange : _pickDay,
            child: Text(
              _range && !_from.isAtSameMomentAs(_to)
                  ? '${format.shortDate(_from)} – ${format.shortDate(_to)}'
                  : format.date(_from),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('calendar-next'),
          tooltip: l10n.calendarNext,
          icon: const Icon(Icons.chevron_right),
          onPressed: () => _shift(1),
        ),
        SegmentedButton<bool>(
          key: const ValueKey('calendar-range-toggle'),
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: false,
              icon: const Icon(Icons.today_outlined),
              tooltip: l10n.calendarDay,
            ),
            ButtonSegment(
              value: true,
              icon: const Icon(Icons.date_range_outlined),
              tooltip: l10n.calendarRange,
            ),
          ],
          selected: {_range},
          onSelectionChanged: (s) {
            recordTaskStep(ref, RecorderActions.calendarSwitchView,
                payload: {'view_mode': s.first ? 'range' : 'day'});
            setState(() {
              _range = s.first;
              if (!_range) _to = _from;
            });
          },
        ),
      ]),
    );
  }

  /// The arrows and the label of what is on screen: "Next 30 days · from
  /// 2 Sep", "1 – 7 Sep", "September 2026". The label opens a date
  /// picker that jumps the anchor.
  Widget _stepBar(AppLocalizations l10n) {
    final format = ref.watch(appFormatProvider);
    final s = _selection;
    final label = switch (s.view) {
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
    return Row(children: [
      IconButton(
        key: const ValueKey('calendar-prev'),
        tooltip: l10n.calendarPrevious,
        icon: const Icon(Icons.chevron_left),
        onPressed: () =>
            _move('previous', () => _selection = _selection.shifted(-1)),
      ),
      Expanded(
        child: TextButton(
          key: const ValueKey('calendar-date-button'),
          onPressed: _jump,
          child: Text(label, overflow: TextOverflow.ellipsis),
        ),
      ),
      IconButton(
        key: const ValueKey('calendar-next'),
        tooltip: l10n.calendarNext,
        icon: const Icon(Icons.chevron_right),
        onPressed: () =>
            _move('next', () => _selection = _selection.shifted(1)),
      ),
    ]);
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

  /// The month grid or the week strip, fed by the page's markers.
  Widget _picker(CalendarPage? page) {
    final groups = <DateTime, Set<CalendarGroup>>{};
    final counts = <DateTime, int>{};
    for (final item in page?.items ?? const <CalendarItem>[]) {
      final d = WorkspaceTime.dateOf(item.at);
      final day = DateTime(d.year, d.month, d.day);
      groups.putIfAbsent(day, () => {}).add(item.kind.group);
      counts[day] = (counts[day] ?? 0) + 1;
    }
    final format = ref.watch(appFormatProvider);
    final s = _selection;
    return switch (s.view) {
      CalendarView.month => CalendarMonthGrid(
          month: s.monthStart,
          selectedDay: s.anchor,
          today: _today,
          groupsByDay: groups,
          isDayOpen: _isDayOpen,
          locale: format.locale,
          onSelect: (day) {
            setState(() => _selection = _selection.withAnchor(day));
            _recordDay(day);
          },
        ),
      CalendarView.week => CalendarWeekStrip(
          weekStart: s.weekStart,
          selectedDay: s.anchor,
          today: _today,
          groupsByDay: groups,
          countsByDay: counts,
          isDayOpen: _isDayOpen,
          locale: format.locale,
          onSelect: (day) {
            setState(() => _selection = _selection.withAnchor(day));
            _recordDay(day);
          },
        ),
      CalendarView.agenda => const SizedBox.shrink(),
    };
  }

  /// The feed the view serves: the whole agenda or week, or the one
  /// selected day of the month (from the month's page).
  Widget _viewFeed(
    BuildContext context,
    CalendarPage page,
    Map<String, String> names,
  ) {
    final l10n = context.l10n;
    final s = _selection;
    final CalendarPage shown;
    final List<DateTime> days;
    final String empty;
    switch (s.view) {
      case CalendarView.agenda:
        shown = page;
        days = [
          for (var i = 0; i < calendarAgendaDays; i++)
            DateTime(s.anchor.year, s.anchor.month, s.anchor.day + i),
        ];
        empty = l10n.calendarAgendaEmpty(calendarAgendaDays);
      case CalendarView.week:
        shown = page;
        days = [
          for (var i = 0; i < 7; i++)
            DateTime(s.weekStart.year, s.weekStart.month, s.weekStart.day + i),
        ];
        empty = l10n.calendarWeekEmpty;
      case CalendarView.month:
        shown = CalendarPage(
          subjectMemberId: page.subjectMemberId,
          locked: page.locked,
          items: [
            for (final item in page.items)
              if (DateUtils.isSameDay(WorkspaceTime.dateOf(item.at), s.anchor))
                item,
          ],
        );
        days = [s.anchor];
        empty = l10n.calendarDayEmpty;
    }
    // The agenda and the week list only the days that carry something (or are closed); the month's
    // single day always shows its header.
    return CalendarFeed(
      page: shown,
      names: names,
      onOpen: _open,
      onRefresh: () async => ref.invalidate(calendarItemsProvider),
      view: s.view,
      today: _today,
      days: days,
      closures: ref.watch(closureDaysProvider).value ?? const [],
      openWeekdays: ref.watch(openWeekdaysProvider).value,
      relative: true,
      coloured: true,
      emptyTitle: empty,
    );
  }

  // ── the filters ────────────────────────────────────────────────────
  Future<void> _pickMember(Map<String, String> names, String? myId) async {
    final l10n = context.l10n;
    final entries = names.entries.toList()..sort((a, b) => compareNames(a.value, b.value));
    final picked = await showAppSheet<String?>(
      context: context,
      builder: (_) => SafeArea(
        child: ListView(children: [
          ListTile(
            key: const ValueKey('calendar-member-me'),
            leading: const Icon(Icons.person_outline),
            title: Text(l10n.calendarMemberMe),
            onTap: () => Navigator.of(context).pop(myId),
          ),
          for (final e in entries)
            if (e.key != myId)
              ListTile(
                key: ValueKey('calendar-member-${e.key}'),
                leading: MemberAvatarByMember(memberId: e.key, name: e.value),
                title: Text(e.value),
                onTap: () => Navigator.of(context).pop(e.key),
              ),
        ]),
      ),
    );
    if (picked == null) return;
    recordTaskStep(ref, RecorderActions.calendarChooseWhose, payload: {
      'calendar_of': picked == myId ? 'mine' : 'someone_else',
    }); // #1881 B
    _whose(picked == myId ? null : picked, _kinds);
  }
}
