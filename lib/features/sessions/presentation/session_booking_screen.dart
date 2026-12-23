// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- Classes: the business's sessions of the weeks its timetable makes ahead, how many places each has left, and what
// the person holds in each. They book a place, join the waiting list of a full class, take a place held for them, or
// cancel (told first when it is late). Every rule is the server's (1078); a refusal is worded by the sessions' refusal
// table, and an answer that never came is sent again with the same request (it is never booked twice).
//
// #4689 -- at the desk the classes are a table (day, time, class, room, teacher, places, the act), not a phone column
// stretched wide; on a phone each is a card. A teacher is named only when they agreed to be shown (1103).
//
// #4816 -- the places column keeps the count once the person booked (their place is a line under it), and the act's
// column is wide enough for its longest word on one line. The act itself: session_booking_act.dart.
//
// #5233 -- the time, room and teacher columns are as wide as their longest value: a time range is never broken, a room
// is named whole (its full name also on hover, focus and long press), and a class with no teacher named says so. The
// places bar is drawn only: the places are said in words, and the act is the row's one named control.
//
// A class joined on request says so under its places; the person asks to join it, sees their request waiting for the
// studio and may withdraw it, all from the class's act.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/calendar_days.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../money/presentation/widgets/session_holdings_button.dart';
import '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider, enabledFeaturesSyncProvider, myMemberProvider, myPermissionsProvider;
import '../domain/class_filter.dart';
import '../domain/session_booking.dart';
import '../domain/session_join_requests.dart';
import '../domain/studio_pages.dart';
import '../providers/class_price_providers.dart';
import '../providers/session_booking_providers.dart';
import '../providers/session_join_request_providers.dart';
import '../providers/session_providers.dart' show sessionWeeksAheadProvider;
import 'appointment_book_button.dart';
import 'class_day_chips.dart';
import 'class_price_words.dart';
import 'column_samples.dart';
import 'session_booking_act.dart';
import 'session_course_strip.dart';
import 'session_join_request_acts.dart';
import 'session_notices_dialog.dart';

/// The booking page's address: the day to show and the session to bring forward.
const _dayParam = 'day';
const _sessionParam = 'session';

/// How many days from today on have a chip of their own; the classes after them share "Later".
const _daysWithChip = 14;

class SessionBookingScreen extends ConsumerWidget {
  const SessionBookingScreen({super.key, this.query = const {}});
  final Map<String, String> query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final memberId = ref.watch(myMemberProvider).value?.id;
    // #4836 -- where the studio's pages show, the page is named as its row: the breadcrumb reads the studio's path.
    final studio = studioPagesShown(ref.watch(enabledFeaturesSyncProvider), ref.watch(myPermissionsProvider));
    return Scaffold(
      appBar: pageBar(
        context,
        title: studio ? l10n.navBookClass : l10n.sessionBookingTitle,
        actions: [
          IconButton(
            key: const ValueKey('session-booking-calendar'),
            icon: const Icon(Icons.calendar_today_outlined),
            tooltip: l10n.sessionBookingTitle,
            onPressed: () => context.go(Routes.calendar),
          ),
          const SessionHoldingsButton(),
          const AppointmentBookButton(), // #3637 an appointment in a practitioner's free time
          const SessionNoticesButton(), // #3639 the notices this person gets
          HelpDot(l10n.sessionBookingTitle, anchor: HelpAnchor.sessionBooking),
        ],
      ),
      body: workspaceId == null || memberId == null
          ? const SizedBox.shrink()
          : Padding(
              padding: AppSpacing.gutterAll,
              child: _Sessions(workspaceId: workspaceId, memberId: memberId, query: query),
            ),
    );
  }
}

class _Sessions extends ConsumerStatefulWidget {
  const _Sessions({required this.workspaceId, required this.memberId, required this.query});
  final Map<String, String> query;

  final String workspaceId;
  final String memberId;

  @override
  ConsumerState<_Sessions> createState() => _SessionsState();
}

class _SessionsState extends ConsumerState<_Sessions> {
  late DateTime? _day = DateTime.tryParse(widget.query[_dayParam] ?? '');

  /// Whether the classes after the days with a chip of their own are shown alone.
  bool _later = false;

  /// Shows the classes of [day] (null: of every day), or with [later] those after the days with a chip.
  void _choose(DateTime? day, {bool later = false}) {
    _day = day;
    _later = later;
  }

  bool _focused = true;
  String get workspaceId => widget.workspaceId;
  String get memberId => widget.memberId;

  @override
  void didUpdateWidget(_Sessions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspaceId != workspaceId || oldWidget.memberId != memberId) _choose(null);
  }

  @override
  Widget build(BuildContext context) {
    final key = (workspaceId: workspaceId, memberId: memberId);
    // the table fills the page, so each read fills it too
    return AsyncReadBody<List<BookableSession>>(
      value: ref.watch(upcomingSessionsProvider(workspaceId)),
      onRetry: () => ref.invalidate(upcomingSessionsProvider(workspaceId)),
      data: (sessions) => AsyncReadBody<List<MySessionBooking>>(
        value: ref.watch(memberSessionBookingsProvider(key)),
        onRetry: () => ref.invalidate(memberSessionBookingsProvider(key)),
        data: (mine) => _table(
          context,
          sessions,
          {
            for (final b in mine)
              if (b.state != SessionBookingState.cancelled) b.sessionId: b,
          },
          // the teacher's name only labels a class: one not read names nobody
          {
            for (final t in (ref.watch(sessionTeachersProvider(workspaceId)).settled ?? const {}).entries) // empty-ok: a label
              t.key: t.value.name,
          },
          _joinOf(sessions),
        ),
      ),
    );
  }

  /// How each class of [sessions] is joined for this person, by id: whether it is asked for, and their latest request.
  /// A request not yet read only hides "waiting": the server refuses a second one in words.
  Map<String, _Join> _joinOf(List<BookableSession> sessions) {
    final on = ref.watch(sessionRequestsOnProvider);
    if (!on) return const {};
    final business = ref.watch(sessionJoinSettingsProvider(workspaceId)).business;
    final requests = ref.watch(myJoinRequestsProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ?? const <JoinRequest>[]; // empty-ok: see above
    return {
      for (final s in sessions)
        s.id: (
          onRequest: effectiveJoinMode(requestsOn: on, session: s.join, business: business) == SessionJoinMode.request,
          request: latestJoinRequest(requests, s),
        ),
    };
  }

  /// #3634 -- the table's chips: a service, a teacher (only one named) or a level narrows the classes, each group offered
  /// when the classes carry two of it; the choices are theirs (the same ones as the class directory's).
  static List<RecordChip<BookableSession>> _chipsOf(List<BookableSession> sessions, Map<String, String> teachers) {
    String serviceKey(BookableSession s) => s.serviceId.isEmpty ? s.serviceName : s.serviceId;
    final groups = [
      ('service', classFilterChoices(sessions, (s) => (key: serviceKey(s), label: s.serviceName)), serviceKey),
      ('practitioner', classFilterChoices(sessions, (s) => (key: s.practitionerId, label: teachers[s.practitionerId] ?? '')),
          (BookableSession s) => s.practitionerId),
      ('level', classFilterChoices(sessions, (s) => (key: s.level, label: s.level)), (BookableSession s) => s.level),
    ];
    return [
      for (final (id, choices, keyOf) in groups)
        if (choices.length > 1)
          for (final c in choices) RecordChip(id: '$id-${c.key}', label: c.label, keeps: (s) => keyOf(s) == c.key),
    ];
  }

  Widget _table(
    BuildContext context,
    List<BookableSession> sessions,
    Map<String, MySessionBooking> mine,
    Map<String, String> teachers,
    Map<String, _Join> joins,
  ) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    DateTime dateOf(BookableSession s) => DateUtils.dateOnly(format.wall(s.startsAt));
    final focus = widget.query[_sessionParam];
    final exact = _focused && focus != null
        ? sessions.where((s) => s.id == focus || mine[s.id]?.id == focus).toList()
        : const <BookableSession>[];
    final days = {for (final s in sessions) dateOf(s)};
    final today = DateUtils.dateOnly(format.wall(ref.watch(clockProvider).now()));
    final laterFrom = addCalendarDays(today, _daysWithChip);
    bool isLater(BookableSession s) => !dateOf(s).isBefore(laterFrom);
    final later = _later && sessions.any(isLater);
    // the weeks the classes were read for: read before them, so known here
    final weeks = ref.watch(sessionWeeksAheadProvider(workspaceId)).settled;
    final read = ref.watch(classPricesProvider(workspaceId));
    // a read that failed says no price at all, whatever was read before: what a pass covers may have changed
    // #4414 kept: the banner above the classes shows the failed read
    final prices = read.hasError ? null : read.value;
    String? priceOf(BookableSession s) => classPriceText(l10n, format, prices?[s.id]);
    final selected = days.contains(_day) ? _day : null;
    SessionBookingAct act(BookableSession s) => SessionBookingAct(
      session: s,
      mine: mine[s.id],
      workspaceId: workspaceId,
      memberId: memberId,
      teacher: teachers[s.practitionerId],
      onRequest: joins[s.id]?.onRequest ?? false,
      request: joins[s.id]?.request,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (exact.isNotEmpty)
          ActionChip(key: const ValueKey('session-booking-all'), label: Text(l10n.calendarDeskAll), onPressed: () => setState(() => _focused = false))
        else if (weeks != null)
          Text(l10n.sessionBookingSubtitle(weeks)),
        SessionCourseStrip(workspaceId: workspaceId, memberId: memberId, sessions: sessions, mine: mine),
        if (days.length > 1 && exact.isEmpty)
          ClassDayChips(
            key: const ValueKey('session-booking-days'),
            days: [for (final s in sessions) dateOf(s)],
            selected: selected,
            format: format,
            onChanged: (day) => setState(() => _choose(day)),
            laterFrom: laterFrom,
            later: later,
            onLater: () => setState(() => _choose(null, later: true)),
          ),
        if (read.hasError) // #4414 kept: ClassPricesUnread shows it with ReadFailureBanner
          ClassPricesUnread(error: read.error!, onRetry: () => ref.invalidate(classPricesProvider(workspaceId))),
        const FormGap(),
        Expanded(
          child: RecordsTable<BookableSession>(
            tableId: 'session-booking',
            rows: exact.isNotEmpty
                ? exact
                : later
                ? sessions.where(isLater).toList()
                : selected == null
                ? sessions
                : sessions.where((s) => dateOf(s) == selected).toList(),
            chips: exact.isNotEmpty ? const [] : _chipsOf(sessions, teachers),
            keyOf: (s) => s.id,
            nameOf: (s) => '${s.serviceName}, ${format.shortDate(s.startsAt)} ${format.time(s.startsAt)}',
            searchText: (s) => [
              format.shortDate(s.startsAt),
              format.time(s.startsAt),
              s.serviceName,
              s.roomName,
              s.level,
              ?teachers[s.practitionerId],
            ].join(' '),
            // a class has no page of its own: its act is in its row
            onOpen: (s) => context.go(Routes.calendarSessionsOn(dateOf(s))),
            empty: Text(weeks == null ? '' : l10n.sessionBookingNone(weeks), key: const ValueKey('session-booking-none')),
            cardBuilder: (context, s) =>
                _SessionTile(
                  session: s,
                  mine: mine[s.id],
                  teacher: teachers[s.practitionerId],
                  join: joins[s.id],
                  price: priceOf(s),
                ),
            // #4951 -- the act outside the card's merged words: its own button, naming its class
            cardAction: (_, s) => act(s),
            // #4951 -- at the desk a row takes no focus of its own (#3891): the keyboard reaches its act in the row's menu
            rowActions: (s) => [_rowAct(context, s, mine[s.id], teachers[s.practitionerId], joins[s.id])],
            columns: _columns(context, sessions, mine, teachers, joins, (act: act, priceOf: priceOf)),
          ),
        ),
      ],
    );
  }

  /// The table's columns (#5233: time, room and teacher measured by their longest value); [row] draws a class's
  /// act and says what the class costs.
  List<RecordColumn<BookableSession>> _columns(
    BuildContext context,
    List<BookableSession> sessions,
    Map<String, MySessionBooking> mine,
    Map<String, String> teachers,
    Map<String, _Join> joins,
    ({Widget Function(BookableSession s) act, String? Function(BookableSession s) priceOf}) row,
  ) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    String timeOf(BookableSession s) => '${format.time(s.startsAt)}–${format.time(s.endsAt)}';
    return [
          RecordColumn(
            id: 'day',
            label: l10n.sessionBookingColumnDay,
            flex: 3,
            hideable: false,
            sortKey: (s) => s.startsAt,
            cell: (_, s) => Text(format.shortDate(s.startsAt), key: ValueKey('session-day-${s.id}')),
          ),
          RecordColumn(
            id: 'time',
            label: l10n.sessionBookingColumnTime,
            flex: 2,
            sample: widestSample(sessions.map(timeOf)),
            cell: (_, s) => Text(timeOf(s), key: ValueKey('session-time-${s.id}'), maxLines: 1, softWrap: false),
          ),
          RecordColumn(
            id: 'class',
            label: l10n.sessionBookingColumnClass,
            flex: 3,
            hideable: false,
            sortKey: (s) => s.serviceName.toLowerCase(),
            cell: (context, s) => _classCell(context, s, row.priceOf(s)),
          ),
          RecordColumn(
            id: 'room',
            label: l10n.sessionTimetableRoom,
            flex: 2,
            shownFrom: WindowClass.expanded,
            sortKey: (s) => s.roomName.toLowerCase(),
            sample: widestSample(sessions.map((s) => s.roomName)),
            cell: (_, s) => Tooltip(
              message: s.roomName,
              excludeFromSemantics: true,
              child: Text(s.roomName, key: ValueKey('session-room-${s.id}'), maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
          RecordColumn(
            id: 'teacher',
            label: l10n.sessionTimetablePractitioner,
            flex: 2,
            shownFrom: WindowClass.expanded,
            sample: widestSample([...teachers.values, twoLineSample(l10n.sessionBookingTeacherNotNamed)]),
            cell: (context, s) => switch (teachers[s.practitionerId]) {
              final String name when name.isNotEmpty => Text(
                name,
                key: ValueKey('session-teacher-${s.id}'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              _ => Text(
                l10n.sessionBookingTeacherNotNamed,
                key: ValueKey('session-teacher-${s.id}'),
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            },
          ),
          RecordColumn(
            id: 'places',
            label: l10n.sessionBookingColumnPlaces,
            flex: 3,
            cell: (context, s) => _placesCell(context, s, mine[s.id], joins[s.id]),
          ),
          RecordColumn(id: 'act', label: '', flex: 4, hideable: false, cell: (_, s) => row.act(s)),
    ];
  }

  /// The class's name and, under it, what it costs: the price wraps rather than being cut short.
  static Widget _classCell(BuildContext context, BookableSession s, String? price) {
    final name = Text(s.serviceName, key: ValueKey('session-class-${s.id}'), overflow: TextOverflow.ellipsis);
    if (price == null) return name;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        name,
        Text(price, key: ValueKey('session-price-${s.id}'), style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  /// #4816 -- the places a class has left, said whatever the person holds; their own place on the line under it.
  static Widget _placesCell(BuildContext context, BookableSession s, MySessionBooking? mine, _Join? join) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        sessionPlacesText(context.l10n, s),
        key: ValueKey('session-places-${s.id}'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      if (join?.onRequest ?? false)
        Text(
          context.l10n.sessionRequestOnRequest,
          key: ValueKey('session-on-request-${s.id}'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      if (sessionMineText(context, s, mine, request: join?.request) case final held?)
        Text(
          held,
          key: ValueKey('session-mine-${s.id}'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      // #5233 -- drawn only: the line above says the places, and a row is not announced as a progress bar
      if (s.capacity > 0)
        ExcludeSemantics(child: LinearProgressIndicator(value: (s.taken / s.capacity).clamp(0.0, 1.0).toDouble())),
    ],
  );

  /// #4951 -- the act of a class in its row's menu at the desk: the same act as its button, run on that class.
  RecordAction<BookableSession> _rowAct(
    BuildContext context,
    BookableSession s,
    MySessionBooking? mine,
    String? teacher,
    _Join? join,
  ) {
    final kind = SessionActKind.of(s, mine, onRequest: join?.onRequest ?? false, request: join?.request);
    final spoken = sessionSpokenName(businessClockFormatOf(context), s, teacher);
    return RecordAction(
      id: kind.keyPart,
      label: kind.word(context.l10n),
      icon: kind.givesUp ? Icons.event_busy_outlined : Icons.event_available_outlined,
      destructive: kind.givesUp,
      onRun: (s) => unawaited(
        SessionActs(context, ref, workspaceId: workspaceId, memberId: memberId)
            .run(kind, s, mine, spoken, request: join?.request),
      ),
    );
  }
}

/// How a class is joined for the person: asked for ([onRequest]) or booked, and their latest request for it.
typedef _Join = ({bool onRequest, JoinRequest? request});

/// A class as a card on a phone: what, when, where and with whom, and where it stands for the person. Its act follows the
/// card (the table's cardAction): a wide one (leave the waiting list) never squeezes the words.
class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session, required this.mine, this.teacher, this.join, this.price});

  final BookableSession session;
  final MySessionBooking? mine;
  final String? teacher;

  /// How the class is joined, where it is joined on request.
  final _Join? join;

  /// What the class costs or that it is covered; null when there is nothing to say.
  final String? price;

  @override
  Widget build(BuildContext context) {
    final format = businessClockFormatOf(context);
    final named = (teacher ?? '').isEmpty ? context.l10n.sessionBookingTeacherNotNamed : teacher;
    final where = [if (session.roomName.isNotEmpty) session.roomName, named].join(' · ');
    return ListTile(
      key: ValueKey('session-${session.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(session.serviceName),
      subtitle: Text(
        [
          format.datesAndTime(DateShape.weekdayDate, session.startsAt),
          where,
          ?price,
          sessionPlacesText(context.l10n, session),
          if (join?.onRequest ?? false) context.l10n.sessionRequestOnRequest,
          ?sessionMineText(context, session, mine, request: join?.request),
        ].join('\n'),
      ),
      isThreeLine: true,
    );
  }
}
