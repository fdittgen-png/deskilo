// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The calendar of a business: one page at every width, with a tab for the person's own dates, the places, the classes and
// what waits for a decision. The days, the view and the open booking are kept from one tab to the next and stand in the
// address, so a reload, a link and the way back open the same thing.
import 'dart:async';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../core/calendar/calendar_item.dart' show CalendarKind;
import '../../core/l10n/context_l10n.dart';
import '../../core/observe/chosen_values.dart' show dateRelation;
import '../../core/observe/task_observer.dart';
import '../../core/time/clock.dart';
import '../../core/ui/adaptive/window_class.dart';
import '../../core/ui/app_tab_bar.dart';
import '../../core/ui/board/board_preferences.dart';
import '../../core/ui/board/board_zones.dart' show BoardDay;
import '../../core/ui/loading_view.dart';
import '../../features/calendar/domain/calendar_tasks.dart';
import '../../features/calendar/providers/calendar_view_request.dart' show calendarAlertsRequestProvider;
import '../../features/events/presentation/widgets/calendar_decisions.dart' show pendingAlertCount;
import '../../features/sessions/domain/session_plan.dart' show PlanColumnSource;
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/business_board.dart';
import '../../features/workspace/presentation/screens/inbox_screen.dart' show InboxFace;
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';
import '../desk_calendar/desk_calendar.dart' show DeskFilter;
import 'calendar_address.dart';
import 'class_filters.dart';
import 'classes_calendar.dart';
import 'my_calendar.dart';
import 'my_calendar_filters.dart';
import 'places_calendar.dart';

class BusinessCalendarPage extends ConsumerStatefulWidget {
  const BusinessCalendarPage({this.query = const {}, super.key});

  /// The words of the address.
  final Map<String, String> query;

  @override
  ConsumerState<BusinessCalendarPage> createState() => _BusinessCalendarPageState();
}

class _BusinessCalendarPageState extends ConsumerState<BusinessCalendarPage> {
  String? _business;

  /// The address another business left standing: its days and its booking say nothing about this one.
  Map<String, String>? _left;

  @override
  void didUpdateWidget(BusinessCalendarPage old) {
    super.didUpdateWidget(old);
    if (!mapEquals(widget.query, old.query)) _left = null;
  }

  @override
  Widget build(BuildContext context) {
    final business = ref.watch(currentWorkspaceProvider.select((read) => read.value?.id)), board = businessBoardOf(ref);
    if (business == null || board == null) return const LoadingView();
    if (_business != null && _business != business) _left = widget.query;
    _business = business;
    final query = _left == null ? widget.query : const <String, String>{};
    return _Calendar(key: ValueKey(business), business: business, board: board, query: query);
  }
}

class _Calendar extends ConsumerStatefulWidget {
  const _Calendar({required this.business, required this.board, required this.query, super.key});

  final String business;
  final BusinessBoard board;
  final Map<String, String> query;

  @override
  ConsumerState<_Calendar> createState() => _CalendarState();
}

typedef _Seen = ({Day anchor, BoardPeriod period, BoardForm form, String? rows});

class _CalendarState extends ConsumerState<_Calendar> {
  /// A board for each tab that draws one, all on the same days; each keeps the form it was left in.
  late final Map<CalendarTab, BoardController> _boards;
  bool _made = false;

  /// The tabs this person has here, and the one asked for by the address or by hand.
  List<CalendarTab> _tabs = const [CalendarTab.mine];
  late CalendarTab _asked;
  String? _booking;
  var _mine = const MyCalendarFilter();
  var _places = const DeskFilter();
  var _classes = const ClassFilter();

  /// What was shown before the step a board tells of, and whether that step is the page's own.
  late _Seen _before;
  bool _quiet = false;

  CalendarTab get _tab => _tabs.contains(_asked) ? _asked : _tabs.first;
  BoardController get _board => _boards[_tab] ?? _boards[CalendarTab.mine]!;
  _Seen get _seen => (anchor: _board.anchor, period: _board.period, form: _board.form, rows: _board.rows);
  Day get _today => widget.board.zone.wallOf(ref.read(clockProvider).now()).day;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_made) return;
    _made = true;
    final address = CalendarAddress.parse(widget.query), features = ref.read(enabledFeaturesSyncProvider);
    final wide = WindowClass.of(context).atLeast(WindowClass.expanded);
    _tabs = _tabsOf(features, ref.read(myPermissionsProvider));
    _asked = _first(wide: wide);
    _boards = {
      for (final tab in const [CalendarTab.mine, CalendarTab.places, CalendarTab.sessions])
        tab: BoardController(
          anchor: address.day ?? _today,
          period: address.period ?? ref.read(boardPreferencesProvider).first(wide: wide),
          form: _usualForm(tab, features),
          rows: tab == CalendarTab.sessions ? PlanColumnSource.rooms.wire : null,
          firstWeekday: widget.board.options.firstWeekday,
        )..addListener(_stepped),
    };
    _follow(address);
  }

  @override
  void didUpdateWidget(_Calendar old) {
    super.didUpdateWidget(old);
    if (mapEquals(widget.query, old.query)) return;
    final address = CalendarAddress.parse(widget.query);
    // the way back to an address of all places takes the one place off
    if (address.tab == CalendarTab.places && address.place == null) _places = _places.withPlace(null);
    _follow(address);
  }

  @override
  void dispose() {
    for (final board in _boards.values) {
      board.dispose();
    }
    super.dispose();
  }

  /// Without the calendar's views a person's dates are a list, as the business asked.
  static BoardForm _usualForm(CalendarTab tab, Set<WorkspaceFeature> features) => switch (tab) {
    CalendarTab.places => BoardForm.resources,
    CalendarTab.mine when !features.contains(WorkspaceFeature.calendarViews) => BoardForm.list,
    _ => BoardForm.times,
  };

  static List<CalendarTab> _tabsOf(Set<WorkspaceFeature> features, Set<WorkspacePermission> permissions) => [
    CalendarTab.mine,
    if (features.contains(WorkspaceFeature.placeBooking)) CalendarTab.places,
    if (features.contains(WorkspaceFeature.sessions) && permissions.contains(WorkspacePermission.manageServices))
      CalendarTab.sessions,
    if (features.contains(WorkspaceFeature.eventsTab)) CalendarTab.alerts,
  ];

  /// What opens first: the business's own board where there is room for it, else the person's dates.
  CalendarTab _first({required bool wide}) =>
      wide && _tabs.length > 1 && _tabs[1] != CalendarTab.alerts ? _tabs[1] : _tabs.first;

  /// Changes the boards without that counting as a step of the person.
  void _quietly(void Function() change) {
    _quiet = true;
    change();
    _quiet = false;
    _before = _seen;
  }

  /// Shows what [address] names, and leaves the rest as it is.
  void _follow(CalendarAddress address) => _quietly(() {
    _asked = address.tab ?? _asked;
    _booking = address.bookingId;
    if (address.memberId case final member?) {
      _mine = MyCalendarFilter(memberId: member, kinds: const {CalendarKind.reservation});
      _places = _places.withMember(member);
    }
    if (address.place case final place?) _places = _places.withPlace(place);
    _showDays(address.day ?? _board.anchor, address.period ?? _board.period);
    // the board asked for, which may stand under its tab only once the person's rights are read
    final board = _boards[_asked];
    if (address.form case final form?) board?.show(form, rows: address.rows);
    board?.selected = _booking;
  });

  void _showDays(Day day, BoardPeriod period) {
    for (final board in _boards.values) {
      board.goTo(day, period: period);
    }
  }

  /// The person moved on: the other boards and the address follow, and what was done is told to who records it.
  void _stepped() {
    if (_quiet) return;
    final was = _before, now = _seen;
    if (was == now) return;
    if (now.period != was.period || now.form != was.form) {
      taskObserver.step(CalendarActions.switchView, payload: {'view_mode': _viewWord(now.period, now.form)});
    } else if (now.anchor != was.anchor) {
      _recordDays(was.anchor, now.anchor, now.period);
    }
    _quietly(() => _showDays(now.anchor, now.period));
    _go();
  }

  void _recordDays(Day was, Day now, BoardPeriod period) {
    if (now == _today) {
      taskObserver.step(CalendarActions.move, payload: const {'direction': 'today'});
    } else if (now == period.step(was, 1) || now == period.step(was, -1)) {
      taskObserver.step(CalendarActions.move, payload: {'direction': now < was ? 'previous' : 'next'});
    } else {
      taskObserver.step(CalendarActions.selectDay, payload: {'date_relation': dateRelation(now.date, _today.date)});
    }
  }

  static String _viewWord(BoardPeriod period, BoardForm form) => switch ((period, form)) {
    (_, BoardForm.list) => 'list',
    (BoardPeriod.threeDays, _) => 'range',
    _ => period.name,
  };

  /// Writes what is shown into the address.
  void _go() {
    setState(() {});
    final location = CalendarAddress(
      tab: _tab,
      day: _board.anchor,
      period: _board.period,
      form: _boards.containsKey(_tab) ? _board.form : null,
      rows: _board.rows,
      bookingId: _booking,
      place: _tab == CalendarTab.places ? _places.place : null,
    ).location;
    context.go(location);
  }

  void _show(CalendarTab tab) {
    if (tab == _tab) return;
    _follow(CalendarAddress(tab: tab));
    _go();
  }

  /// Takes [next] over; the address names the place, so it follows when that was taken off.
  void _filterPlaces(DeskFilter next) {
    final samePlace = next.place == _places.place;
    _places = next;
    samePlace ? setState(() {}) : _go();
  }

  void _openBooking(String? id) {
    _booking = id;
    _board.selected = id;
    _go();
  }

  /// The bell, an alert tapped and the path of the events ask for the alerts; taken once, off the build frame.
  void _takeAlertsRequest() {
    if (!ref.watch(calendarAlertsRequestProvider) || !_tabs.contains(CalendarTab.alerts)) return;
    scheduleMicrotask(() {
      if (!mounted || !ref.read(calendarAlertsRequestProvider)) return;
      ref.read(calendarAlertsRequestProvider.notifier).consume();
      _show(CalendarTab.alerts);
    });
  }

  @override
  Widget build(BuildContext context) {
    final features = ref.watch(enabledFeaturesSyncProvider);
    ref.listen(
      enabledFeaturesSyncProvider.select((features) => features.contains(WorkspaceFeature.calendarViews)),
      (_, _) => _quietly(
        () => _boards[CalendarTab.mine]!.form = _usualForm(CalendarTab.mine, ref.read(enabledFeaturesSyncProvider)),
      ),
    );
    _tabs = _tabsOf(features, ref.watch(myPermissionsProvider));
    _before = _seen;
    _takeAlertsRequest();
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_tabs.length > 1) _CalendarTabs(tabs: _tabs, current: _tab, onTab: _show),
          Expanded(child: _page()),
        ],
      ),
    );
  }

  Widget _page() => switch (_tab) {
    CalendarTab.mine => MyCalendar(
      controller: _board,
      board: widget.board,
      filter: _mine,
      onFilter: (next) => setState(() => _mine = next),
      onAlerts: _tabs.contains(CalendarTab.alerts) ? () => _show(CalendarTab.alerts) : null,
    ),
    CalendarTab.places => PlacesCalendar(
      controller: _board,
      board: widget.board,
      filter: _places,
      onFilter: _filterPlaces,
      bookingId: _booking,
      onBooking: _openBooking,
    ),
    CalendarTab.sessions => ClassesCalendar(
      workspaceId: widget.business,
      controller: _board,
      board: widget.board,
      filter: _classes,
      onFilter: (next) => setState(() => _classes = next),
    ),
    CalendarTab.alerts => const InboxFace(key: ValueKey('calendar-alerts-view')),
  };
}

/// The tabs, which follow the address as well as the finger.
class _CalendarTabs extends ConsumerStatefulWidget {
  const _CalendarTabs({required this.tabs, required this.current, required this.onTab});

  final List<CalendarTab> tabs;
  final CalendarTab current;
  final ValueChanged<CalendarTab> onTab;

  @override
  ConsumerState<_CalendarTabs> createState() => _CalendarTabsState();
}

class _CalendarTabsState extends ConsumerState<_CalendarTabs> with TickerProviderStateMixin {
  late TabController _controller = _controllerOf();

  int get _index => widget.tabs.indexOf(widget.current);

  TabController _controllerOf() => TabController(length: widget.tabs.length, initialIndex: _index, vsync: this);

  @override
  void didUpdateWidget(_CalendarTabs old) {
    super.didUpdateWidget(old);
    if (widget.tabs.length != old.tabs.length) {
      _controller.dispose();
      _controller = _controllerOf();
    } else if (_controller.index != _index) {
      _controller.animateTo(_index);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppTabBar(
    barKey: const ValueKey('calendar-tabs'),
    controller: _controller,
    onTap: (index) => widget.onTab(widget.tabs[index]),
    tabs: [for (final tab in widget.tabs) _tab(context.l10n, tab)],
  );

  AppTab _tab(AppLocalizations l10n, CalendarTab tab) {
    final key = ValueKey('calendar-tab-${tab.name}');
    if (tab != CalendarTab.alerts) {
      return AppTab(switch (tab) {
        CalendarTab.mine => l10n.calendarTabMine,
        CalendarTab.places => l10n.calendarBoardPlaces,
        _ => l10n.calendarBoardSessions,
      }, key: key);
    }
    final waiting = pendingAlertCount(ref);
    return AppTab(
      l10n.calendarViewAlerts,
      key: key,
      badge: waiting,
      badgeWords: waiting == null ? l10n.calendarAlertsCountUnknown : l10n.calendarAlertsNew(waiting),
    );
  }
}
