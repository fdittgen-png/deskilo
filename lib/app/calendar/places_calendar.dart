// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every place of a business and who has it: the places beside the hours of a day or the days of a week, the hours alone,
// or a list, which is a table with prices where there is room for one. Free time is taken by drawing on it; a booking of
// one's own, and for whoever runs the desk anybody's, is carried to another time or place. The booking opened stands beside
// the board, or over it on a small screen.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/l10n/customer_name_text.dart';
import '../../core/places/plan_places.dart';
import '../../core/places/plan_places_provider.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/kept_unless_refused.dart';
import '../../core/state/settled_value.dart';
import '../../core/storage/pane_width_store.dart';
import '../../core/time/clock.dart';
import '../../core/ui/adaptive/window_class.dart';
import '../../core/ui/board/app_board.dart';
import '../../core/ui/board/board_file.dart';
import '../../core/ui/board/board_filters.dart';
import '../../core/ui/board/board_preferences.dart' show CalendarColour;
import '../../core/ui/board/board_tools.dart';
import '../../core/ui/board/board_zones.dart' show BoardDay;
import '../../core/ui/inline_banner.dart';
import '../../core/ui/kit/list_detail_scaffold.dart';
import '../../features/events/providers/waiting_bookings.dart' show waitingBookingIdsProvider;
import '../../features/plan/domain/level.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/domain/reservation_calendar_file.dart';
import '../../features/reservations/presentation/widgets/my_reservations_layout.dart' show myReservationStatusWords;
import '../../features/reservations/presentation/widgets/resource_row_info.dart' show deskKindWords;
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/business_board.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';
import '../desk_calendar/desk_booking_form.dart' show DrawnTimes;
import '../desk_calendar/desk_booking_pane.dart';
import '../desk_calendar/desk_booking_stage.dart';
import '../desk_calendar/desk_bookings_table.dart';
import '../desk_calendar/desk_calendar.dart';
import '../desk_calendar/desk_calendar_providers.dart';
import '../desk_calendar/desk_new_booking.dart';
import 'booking_moves.dart';
import 'bookings_export.dart';
import 'place_filters.dart';

class PlacesCalendar extends ConsumerStatefulWidget {
  const PlacesCalendar({
    required this.controller,
    required this.board,
    required this.filter,
    required this.onFilter,
    required this.bookingId,
    required this.onBooking,
    super.key,
  });

  /// The room a week keeps beside an open booking: the names of the places and five days, the others a swipe away.
  static const double weekMin = 144 + 5 * 80;

  final BoardController controller;
  final BusinessBoard board;
  final DeskFilter filter;
  final ValueChanged<DeskFilter> onFilter;

  /// The booking open beside the board, and how another is opened, or none.
  final String? bookingId;
  final ValueChanged<String?> onBooking;

  @override
  ConsumerState<PlacesCalendar> createState() => _PlacesCalendarState();
}

class _PlacesCalendarState extends ConsumerState<PlacesCalendar> {
  late final _editing = BoardEditing<Reservation>(apply: _apply, rules: [withinRights, _judge, _taken]);

  /// What the last build drew, for the rules and the forms. The places stay while other weeks are on their way.
  DeskCalendarData? _data;
  List<DeskPlace> _places = const [];
  List<BoardItem<Reservation>> _held = const [];
  bool _exporting = false;

  /// The place the filter names, on the plan; null without one, and while the plan is not read or no longer has it.
  PlaceScope? _scope;

  /// What had the keyboard when a booking opened; it is given back when the booking closes.
  FocusNode? _before;

  BoardController get _board => widget.controller;
  BoardZone get _zone => widget.board.zone;

  List<DeskPlace> get _seats => [
    for (final place in _places)
      if (place.seat != null) place,
  ];

  @override
  void dispose() {
    _editing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, wide = WindowClass.of(context).atLeast(WindowClass.expanded);
    keepBookingRules(ref);
    final names =
        ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
        const <String, String>{}; // empty-ok: a name not read is not invented
    final span = (from: _board.weeks.first.date, to: (_board.weeks.last + 1).date);
    final read = keptUnlessRefused(ref.watch(deskCalendarDataProvider(span)));
    final asked = _askPlace(), waits = asked.waits != null;
    if (read.value case final data?) _take(data, names);
    final data = waits ? null : _data;
    List<BoardFilterChoice<DeskFilter>> choices(DeskFilter filter) =>
        placeChoices(l10n, filter, levels: data?.levels ?? const [], members: names, placeName: asked.name);
    final mayBook =
        ref.watch(myPermissionsProvider).contains(WorkspacePermission.makeReservations) && _seats.isNotEmpty;
    final entries = switch (read.value) {
      final known? when !waits => _entries(known, names),
      _ => null,
    };
    final shown = _bookingsOf(entries ?? const []);
    final book = mayBook ? () => unawaited(_book(_seats.first, _bookableDay())) : null;
    final board = AppBoard<Reservation>(
      key: const ValueKey('places-calendar'),
      controller: _board,
      read: asked.waits ?? read,
      items: entries,
      onRetry: () => ref
        ..invalidate(deskCalendarDataProvider)
        ..invalidate(planPlacesProvider),
      zone: _zone,
      compact: widget.board.compact,
      options: widget.board.options.copyWith(creates: mayBook),
      hours: widget.board.hours,
      resources: data == null ? const [] : _resources(data),
      editing: _editing,
      onOpen: (entry) => _open(entry.id),
      onNew: book,
      sign: (entry) => _signOf(entry.data.status),
      forms: const [BoardForm.resources, BoardForm.times, BoardForm.list],
      list: wide && data != null
          ? DeskBookingsTable(
              bookings: shown,
              names: names,
              placeNames: data.names,
              onOpen: (booking) => _open(booking.id),
              period: _prices(),
            )
          : null,
      filters: BoardFilterLine(inUse: choicesInUse(l10n, choices(widget.filter)), onChanged: widget.onFilter),
      tools: _tools(
        choices,
        onNew: book,
        onExport: _exporting || data == null || shown.isEmpty ? null : () => unawaited(_export(shown, data, names)),
        onSave: entries == null || shown.isEmpty ? null : () => unawaited(_save(entries)),
      ),
    );
    return PopScope(
      canPop: widget.bookingId == null,
      onPopInvokedWithResult: (popped, _) => popped ? null : _close(),
      child: Column(
        children: [
          const UnreadableRowsNotice(areas: [reservationsArea]),
          if (asked.gone)
            InlineBanner(
              key: const ValueKey('calendar-place-gone'),
              icon: Icons.info_outline,
              severity: InlineBannerSeverity.info,
              text: l10n.calendarPlaceGone,
              actionLabel: MaterialLocalizations.of(context).okButtonLabel,
              onAction: () => widget.onFilter(widget.filter.withPlace(null)),
            ),
          Expanded(
            child: DeskBookingStage(
              listMin: _board.period == BoardPeriod.week && _board.form != BoardForm.list
                  ? PlacesCalendar.weekMin
                  : ListDetailMetrics.listMin,
              paneStore: ref.watch(paneWidthStoreProvider),
              selected: widget.bookingId,
              onClose: _close,
              list: board,
              pane: (id) => DeskBookingPane(
                key: ValueKey('desk-pane-$id'),
                bookingId: id,
                known: data?.reservations.where((booking) => booking.id == id).firstOrNull,
                names: names,
                placeNames: data?.names ?? const {},
                onClose: _close,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The sign of a booking: somebody has come.
  static IconData? _signOf(ReservationStatus status) => switch (status) {
    ReservationStatus.checkedIn || ReservationStatus.completed => Icons.check,
    _ => null,
  };

  /// Narrows the board to the place the filter asks for: the read of the plan while it [waits] for it, since all places would
  /// pass for the one until then; its [name] with the way to it; or that it is [gone] from the plan.
  ({AsyncValue<PlanPlaces>? waits, bool gone, String? name}) _askPlace() {
    _scope = null;
    final wanted = widget.filter.place;
    if (wanted == null) return (waits: null, gone: false, name: null);
    final read = keptUnlessRefused(ref.watch(planPlacesProvider));
    final plan = read.value;
    if (plan == null) return (waits: read, gone: false, name: null);
    final at = plan[wanted];
    if (at == null) return (waits: null, gone: true, name: null);
    _scope = PlaceScope(plan, at);
    return (waits: null, gone: false, name: plan.fullPath(at));
  }

  /// What can be done here; [onNew] is null for whoever may not book, the others while there is nothing to hand out.
  List<BoardTool> _tools(
    List<BoardFilterChoice<DeskFilter>> Function(DeskFilter filter) choices, {
    required VoidCallback? onNew,
    required VoidCallback? onExport,
    required VoidCallback? onSave,
  }) {
    final l10n = context.l10n;
    return [
      if (onNew != null)
        BoardTool(
          toolKey: 'new',
          icon: Icons.add,
          label: l10n.calendarDeskNew,
          onPressed: onNew,
          place: BoardToolPlace.primary,
        ),
      BoardTool(
        toolKey: 'filters',
        icon: Icons.filter_list,
        label: l10n.calendarFilters,
        onPressed: () => unawaited(
          openBoardFilters(context, filter: widget.filter, fields: choiceFields(choices), onChanged: widget.onFilter),
        ),
        place: BoardToolPlace.beside,
      ),
      BoardTool(
        toolKey: 'export',
        icon: Icons.table_view_outlined,
        label: l10n.calendarDeskExport,
        onPressed: onExport,
      ),
      if (ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.calendarFileExport))
        BoardTool(
          toolKey: 'calendar-file',
          icon: Icons.download_outlined,
          label: l10n.meCalendarDownload,
          onPressed: onSave,
        ),
    ];
  }

  bool get _amongHours =>
      _board.period == BoardPeriod.day || _board.form == BoardForm.times && _board.period != BoardPeriod.month;

  void _take(DeskCalendarData data, Map<String, String> names) {
    _data = data;
    _held = [
      for (final booking in data.reservations)
        if (booking.isActive) _entry(booking, data, names),
    ];
    _places = deskPlaceRows(
      plans: data.plans,
      filter: widget.filter,
      bookings: _kept(data),
      names: data.names,
      levelOf: data.levelOf,
      scope: _scope,
    );
  }

  List<Reservation> _kept(DeskCalendarData data) => deskBookingsIn(
    data.reservations,
    widget.filter,
    from: _zone.instantOf(_board.weeks.first, 0),
    to: _zone.instantOf(_board.weeks.last + 1, 0),
    facts: data.facts,
    scope: _scope,
  );

  List<BoardItem<Reservation>> _entries(DeskCalendarData data, Map<String, String> names) => [
    for (final booking in _kept(data)) _entry(booking, data, names),
  ];

  BoardItem<Reservation> _entry(Reservation booking, DeskCalendarData data, Map<String, String> names) {
    final l10n = context.l10n, place = bookingTargetId(booking);
    final waiting = ref.watch(waitingBookingIdsProvider).contains(booking.id);
    final said = myReservationStatusWords(l10n, booking.status, waiting: waiting);
    return BoardItem(
      id: booking.id,
      title: customerNameText(l10n, names[booking.memberId]),
      detail: switch (booking.status) {
        ReservationStatus.checkedIn || ReservationStatus.completed => said,
        // the normal course says nothing, and what waits or was called off is said as such
        ReservationStatus.reserved || ReservationStatus.cancelled || ReservationStatus.released => '',
      },
      placement: Placement(start: booking.startsAt, end: booking.endsAt, resourceId: place),
      data: booking,
      status: switch (booking.status) {
        ReservationStatus.cancelled || ReservationStatus.released => ItemStatus.cancelled,
        ReservationStatus.reserved when waiting => ItemStatus.waiting,
        _ => ItemStatus.confirmed,
      },
      statusWords: said,
      tone: switch (widget.board.colour) {
        CalendarColour.what => data.kindOf[place]?.name ?? '',
        CalendarColour.who => booking.memberId,
        CalendarColour.where => place,
      },
      acts: bookingActs(ref, booking, amongHours: _amongHours),
    );
  }

  List<BoardResource> _resources(DeskCalendarData data) {
    final l10n = context.l10n, levels = levelLabels(data.levels);
    return [
      for (final place in _places)
        BoardResource(
          id: place.id,
          title: _titleOf(l10n, place),
          group: levels.length < 2 ? '' : levels[place.levelId] ?? l10n.calendarDeskNoLevel,
        ),
    ];
  }

  /// A place called by a number alone says what it is: "Desk 15", never a bare "15".
  static String _titleOf(AppLocalizations l10n, DeskPlace place) => switch (place.seat) {
    final seat? when int.tryParse(place.name.trim()) != null =>
      '${deskKindWords(l10n, seat.resourceKind)} ${place.name.trim()}',
    _ => place.name,
  };

  /// The bookings of the days shown, which the weeks around them may exceed.
  List<Reservation> _bookingsOf(List<BoardItem<Reservation>> entries) {
    final from = _zone.instantOf(_board.range.first, 0), to = _zone.instantOf(_board.range.last + 1, 0);
    return [
      for (final entry in entries)
        if (entry.start.isBefore(to) && entry.end.isAfter(from)) entry.data,
    ];
  }

  BookingPricePeriod? _prices() => switch (ref.watch(currentWorkspaceProvider.select((read) => read.value?.id))) {
    final id? => (
      workspaceId: id,
      from: _zone.instantOf(_board.range.first, 0),
      to: _zone.instantOf(_board.range.last + 1, 0),
    ),
    null => null,
  };

  void _open(String id) {
    // read once the focus a tap asked for has moved, which it does in a microtask
    if (widget.bookingId == null) scheduleMicrotask(() => _before = FocusManager.instance.primaryFocus);
    widget.onBooking(id);
  }

  void _close() {
    final back = _before;
    _before = null;
    widget.onBooking(null);
    if (back == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (back.context != null && back.canRequestFocus) back.requestFocus();
    });
  }

  Verdict _judge(BoardChange<Reservation> change, BoardFacts<Reservation> facts) {
    final place = change.after?.resourceId, seat = _seats.where((seat) => seat.id == place).firstOrNull?.seat;
    // an office, a desk or a level is booked whole, from the plan
    final onto = place != null && (change.item == null || change.changesResource);
    if (onto && seat == null) return const Blocks(BoardIssue.notAllowed);
    return judgeBooking(ref, context.l10n, change, facts, seat: seat);
  }

  /// One booking at a time on a place, those the filter hides included.
  Verdict _taken(BoardChange<Reservation> change, BoardFacts<Reservation> facts) => oneAtATime(
    change,
    BoardFacts(items: _held, hours: facts.hours, resourceHours: facts.resourceHours, zone: facts.zone, now: facts.now),
  );

  Future<ChangeResult<Reservation>> _apply(BoardChange<Reservation> change) async {
    final booking = change.item?.data, after = change.after!;
    if (booking == null) {
      final seats = _seats, place = seats.where((seat) => seat.id == after.resourceId).firstOrNull ?? seats.first;
      final made = await _book(
        place,
        _zone.wallOf(after.start).day,
        drawn: after.allDay ? null : (start: after.start, end: after.end),
      );
      // the booking's own form said it is made, and it is cancelled where it is opened
      return made ? const Applied() : const Declined();
    }
    final to = change.changesResource ? _places.where((place) => place.id == after.resourceId).firstOrNull : null;
    final called = to == null ? null : _titleOf(context.l10n, to);
    return moveBooking(context, ref, change, booking, zone: _zone, to: called);
  }

  /// The day shown, or today once that is over: nobody books backwards by accident.
  Day _bookableDay() {
    final today = _zone.wallOf(ref.read(clockProvider).now()).day;
    final past = ref.read(bookingPoliciesProvider).value?.allowPastBookings ?? false;
    return _board.anchor < today && !past ? today : _board.anchor;
  }

  Future<bool> _book(DeskPlace place, Day day, {DrawnTimes? drawn}) =>
      showDeskNewBooking(context, ref, (seats: _seats, place: place, day: day.date, drawn: drawn, capOf: _nextOn));

  /// When the next booking of [place] at or after [from] begins.
  DateTime? _nextOn(DeskPlace place, DateTime from) => ([
    for (final entry in _held)
      if (entry.placement.resourceId == place.id && !entry.start.isBefore(from)) entry.start,
  ]..sort()).firstOrNull;

  Future<void> _export(List<Reservation> bookings, DeskCalendarData data, Map<String, String> names) async {
    setState(() => _exporting = true);
    try {
      await exportBookings(
        context,
        ref,
        bookings,
        days: _board.range,
        period: _prices(),
        names: (members: names, places: data.names),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// The bookings on screen as a calendar file, one entry for each, called by who has it and placed where it is.
  Future<void> _save(List<BoardItem<Reservation>> entries) async {
    final name = ref.read(currentWorkspaceProvider).value?.name ?? '';
    final installation = await ref.read(installationProvider.future);
    if (!mounted) return;
    final places = _data?.names ?? const <String, String>{};
    final events = eventsOf(
      entries,
      days: _board.range,
      zone: _zone,
      uid: (entry) => reservationUid(installation, entry.id),
      place: (entry) => [entry.data.spaceNameFrom(places), name].where((part) => part.isNotEmpty).join(', '),
    );
    await saveBoardFile(context, ref, events: events, from: _board.range.first, name: name);
  }
}
