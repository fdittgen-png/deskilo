// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- Roster: the sessions of a day with how many came and how many are booked, mine or all of them
// (the server answers all only to those who may see every practitioner's). A tap opens the session's people.
// #4691 -- a person who gives no class opens on all of them; at the desk the chosen session's people stand beside the list.
// #4356 -- the bar offers to book an appointment for a client.
// #5255 -- on a session of "Mine" still to come, the practitioner asks for a substitute.
// The requests to join a class waiting for a decision stand above the day, for whoever may decide them.
// The rooms held stand above it too, and a room is reserved from here.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/calendar/calendar_item.dart' show CalendarGroup;
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/calendar_days.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/calendar/calendar_week_strip.dart';
import '../../../core/ui/calendar/period_button.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider;
import '../domain/session_room_reservations.dart';
import '../domain/session_roster.dart';
import '../providers/session_room_reservation_providers.dart';
import '../providers/session_roster_providers.dart';
import 'appointment_book_button.dart' show AppointmentForClientButton;
import 'session_join_requests_panel.dart';
import 'session_roster_screen.dart' show SessionRosterView;
import 'session_substitute_sheet.dart';
import 'widgets/session_room_holds.dart';

class SessionRosterDayScreen extends ConsumerStatefulWidget {
  const SessionRosterDayScreen({super.key, this.initialDay, this.mine, this.sessionId});

  /// The query parameters of its address: the day shown, and whether the reader chose their own classes or all.
  static const dayQuery = 'day';
  static const mineQuery = 'mine';

  /// The day it opens on; null is today.
  final DateTime? initialDay;

  /// The scope the reader chose before; null while they chose none.
  final bool? mine;

  /// The class the address names, its people beside the day's list; null shows the day alone.
  final String? sessionId;

  @override
  ConsumerState<SessionRosterDayScreen> createState() =>
      _SessionRosterDayScreenState();
}

class _SessionRosterDayScreenState
    extends ConsumerState<SessionRosterDayScreen> {
  /// Days away from today: the picker moves it forward and back.
  int _offset = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialDay case final initial?) {
      final today = ref.read(businessDateOfProvider)(ref.read(clockProvider).now());
      _offset = calendarDaysBetween(today, initial);
    }
  }

  /// The scope the person chose; until then, theirs when they give classes, all of them when they give none.
  late bool? _mine = widget.mine;

  /// The query that brings back the day [offset] days from today in the scope chosen.
  Map<String, String> _query(int offset) {
    final today = ref.read(businessDateOfProvider)(ref.read(clockProvider).now());
    return {
      SessionRosterDayScreen.dayQuery: isoDay(addCalendarDays(today, offset)),
      if (_mine case final mine?) SessionRosterDayScreen.mineQuery: '$mine',
    };
  }

  /// Shows the people of the class [id] beside the list, under the class's own address: Back returns to the day,
  /// however many classes were looked at.
  void _openBeside(String id) {
    final address = Uri(path: Routes.sessionRosterOf(id), queryParameters: _query(_offset)).toString();
    widget.sessionId == null ? context.push(address) : context.replace(address);
  }

  /// Shows the day [offset] days from today; the address of a class no longer shown gives way to the day's.
  void _show(int offset, bool? mine) {
    setState(() {
      _offset = offset;
      _mine = mine;
    });
    if (widget.sessionId == null) return;
    context.replace(Uri(path: Routes.sessionRoster, queryParameters: _query(offset)).toString());
  }

  void _moveDay(int by) => _show(_offset + by, _mine);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final today = ref.watch(businessDateOfProvider)(
      ref.watch(clockProvider).now(),
    );
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(l10n.sessionRosterTitle),
        actions: [
          const AppointmentForClientButton(), // #4356
          HelpDot(l10n.sessionRosterTitle, anchor: HelpAnchor.sessionRoster),
        ],
      ),
      body: workspaceId == null
          ? const SizedBox.shrink()
          : AsyncReadBody<bool>(
              value: ref.watch(
                rosterTeachesProvider((workspaceId: workspaceId, today: today)),
              ),
              onRetry: () => ref.invalidate(
                rosterTeachesProvider((workspaceId: workspaceId, today: today)),
              ),
              data: (teaches) => LayoutBuilder(
                builder: (context, box) => _layout(
                  workspaceId: workspaceId,
                  day: addCalendarDays(today, _offset),
                  teaches: teaches,
                  // content-fit: a list of 400 beside a session's people that keep a form column's width
                  beside: box.maxWidth >= rosterBesideFrom,
                ),
              ),
            ),
    );
  }

  /// #4691 -- below the desk a column, the session's people a page of their own; at the desk the day's classes as a
  /// list beside the chosen one's people, the day switcher above the list.
  Widget _layout({
    required String workspaceId,
    required DateTime day,
    required bool teaches,
    required bool beside,
  }) {
    // whoever holds a room for their own work without giving a class has something of their own too
    final weekStart = startOfWeek(day, weekStartOf(appFormatOf(context)));
    final held = ref.watch(sessionRoomHoldsProvider(roomHoldWeek(workspaceId, weekStart))).shownRead(filming: ref.watch(recordingPrivacyProvider)).value;
    final own = [for (final h in held ?? const <RoomHold>[]) if (h.mine) h]; // empty-ok: marked once read
    final ofOwn = teaches || own.isNotEmpty;
    final mine = ofOwn && (_mine ?? teaches);
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DaySwitcher(day: day, onMove: _moveDay),
        CalendarWeekStrip(
          weekStart: weekStart,
          selectedDay: day,
          today: addCalendarDays(day, -_offset),
          // the days the reader holds a room on
          groupsByDay: {
            for (final h in own) ref.watch(businessDateOfProvider)(h.heldFrom): const {CalendarGroup.bookings},
          },
          countsByDay: const {},
          onSelect: (date) => _moveDay(calendarDaysBetween(day, date)),
        ),
        if (_offset != 0)
          TextButton(
            key: const ValueKey('roster-today'),
            onPressed: () => _moveDay(-_offset),
            child: Text(context.l10n.calendarToday),
          ),
        // "Mine" is offered to someone who gives classes or holds a room: to anyone else it is always empty.
        if (ofOwn) ...[
          const FormGap(),
          _ScopeChoice(
            key: const ValueKey('roster-scope-choice'),
            mine: mine,
            onChanged: (value) => _show(_offset, value),
          ),
        ],
        // the requests to join waiting for whoever may decide them, whatever their day
        SessionJoinRequestsPanel(workspaceId: workspaceId),
        RoomReserveButton(workspaceId: workspaceId, day: day),
        SessionRoomHolds(workspaceId: workspaceId, day: day, weekStart: weekStart, mine: mine),
        const FormGap(),
        _Day(
          workspaceId: workspaceId,
          day: day,
          mine: mine,
          selected: beside ? widget.sessionId : null,
          onOpen: beside ? _openBeside : null,
        ),
      ],
    );
    if (!beside) {
      return SingleChildScrollView(
        padding: AppSpacing.gutterAll,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
            child: list,
          ),
        ),
      );
    }
    final selected = widget.sessionId;
    return Padding(
      padding: AppSpacing.gutterAll,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _listWidth,
            child: SingleChildScrollView(child: list),
          ),
          const VerticalDivider(width: AppSpacing.xl),
          Expanded(
            child: SingleChildScrollView(
              key: const ValueKey('roster-beside'),
              child: selected == null
                  ? Card.outlined(
                      child: Padding(
                        padding: AppSpacing.gutterAll,
                        child: Column(children: [
                          Icon(Icons.fact_check_outlined, color: Theme.of(context).colorScheme.primary),
                          const FormGap(),
                          Text(
                            businessClockFormatOf(context).dates(DateShape.weekdayDate).format(day),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(context.l10n.sessionRosterChooseOne, key: const ValueKey('roster-choose-one')),
                        ]),
                      ),
                    )
                  : SessionRosterView(
                      key: ValueKey('roster-beside-$selected'),
                      workspaceId: workspaceId,
                      sessionId: selected,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// From this width the day's list and one session's people stand side by side.
const double rosterBesideFrom = 840;

/// The day's list beside the people.
const double _listWidth = 400;

class _DaySwitcher extends StatelessWidget {
  const _DaySwitcher({required this.day, required this.onMove});

  final DateTime day;
  final ValueChanged<int> onMove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        IconButton(
          key: const ValueKey('roster-previous-day'),
          tooltip: l10n.sessionRosterPreviousDay,
          icon: const Icon(Icons.chevron_left),
          onPressed: () => onMove(-1),
        ),
        Expanded(
          child: PeriodButton(
            day: day,
            onPick: (date) => onMove(calendarDaysBetween(day, date)),
            child: Text(
              // #4691 -- a business date: the day alone, never a midnight time.
              businessClockFormatOf(context).dates(DateShape.weekdayDate).format(day),
              key: const ValueKey('roster-day'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('roster-next-day'),
          tooltip: l10n.sessionRosterNextDay,
          icon: const Icon(Icons.chevron_right),
          onPressed: () => onMove(1),
        ),
      ],
    );
  }
}

class _ScopeChoice extends StatelessWidget {
  const _ScopeChoice({required this.mine, required this.onChanged, super.key});

  final bool mine;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SegmentedButton<bool>(
      key: const ValueKey('roster-scope'),
      showSelectedIcon: false,
      segments: [
        ButtonSegment(
          value: true,
          label: Text(
            l10n.sessionRosterMine,
            key: const ValueKey('roster-scope-mine'),
          ),
        ),
        ButtonSegment(
          value: false,
          label: Text(
            l10n.sessionRosterAll,
            key: const ValueKey('roster-scope-all'),
          ),
        ),
      ],
      selected: {mine},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}

class _Day extends ConsumerWidget {
  const _Day({
    required this.workspaceId,
    required this.day,
    required this.mine,
    this.selected,
    this.onOpen,
  });

  final String workspaceId;
  final DateTime day;
  final bool mine;

  /// At the desk: the session shown beside the list, and how a tap chooses one (else a tap opens its page).
  final String? selected;
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (workspaceId: workspaceId, day: day, mine: mine);
    final now = ref.watch(clockProvider).now();
    return AsyncReadBody<List<RosterDaySession>>.part(
      value: ref.watch(rosterDayProvider(key)).shownRead(filming: ref.watch(recordingPrivacyProvider)),
      onRetry: () => ref.invalidate(rosterDayProvider(key)),
      data: (sessions) => sessions.isEmpty
          ? Text(
              context.l10n.sessionRosterNone,
              key: const ValueKey('roster-none'),
            )
          : Column(
              children: [
                for (final s in sessions)
                  _SessionTile(
                    session: s,
                    selected: s.id == selected,
                    onOpen: onOpen,
                    // #5255 -- the practitioner's own session, still planned and not yet started
                    onSubstitute: mine && s.state == RosterSessionState.scheduled && s.startsAt.isAfter(now)
                        ? () => showSubstituteSheet(context, workspaceId: workspaceId, session: s)
                        : null,
                  ),
              ],
            ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.session,
    required this.selected,
    required this.onOpen,
    this.onSubstitute,
  });

  final RosterDaySession session;
  final bool selected;
  final ValueChanged<String>? onOpen;

  /// Asks for a substitute; null when the session is not the caller's own still to come.
  final VoidCallback? onSubstitute;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final where = [
      if (session.room case final room? when room.isNotEmpty) room,
      session.practitioner,
    ];
    void open() => switch (onOpen) {
      final open? => open(session.id),
      null => context.push(Routes.sessionRosterOf(session.id)),
    };
    final time = format.time(session.startsAt);
    final tile = ListTile(
      key: ValueKey('roster-session-${session.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
      selectedColor: Theme.of(context).colorScheme.onPrimaryContainer,
      leading: Icon(selected ? Icons.check_circle : Icons.groups_outlined),
      title: Text('${format.time(session.startsAt)} · ${session.service}'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${where.where((w) => w.isNotEmpty).join(' · ')}\n'
            '${l10n.sessionRosterCounts(session.attended, session.booked, session.capacity)}',
          ),
          if (session.capacity > 0)
            LinearProgressIndicator(value: (session.booked / session.capacity).clamp(0.0, 1.0).toDouble()),
        ],
      ),
      isThreeLine: true,
      selected: selected,
      trailing: onOpen == null ? const Icon(Icons.chevron_right) : null,
      onTap: open,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // one button with one name: the words and the bar inside it are drawn, never announced one by one
        Semantics(
          container: true,
          button: true,
          selected: selected,
          label: session.capacity > 0
              ? l10n.sessionRosterSpoken(session.service, time, session.booked, session.capacity)
              : '${session.service}, $time',
          // recorder-key-exempt: the tile inside it is the control and carries the key
          onTap: open,
          excludeSemantics: true,
          child: tile,
        ),
        if (onSubstitute case final ask?)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: ValueKey('roster-substitute-${session.id}'),
              icon: const Icon(Icons.person_search_outlined),
              onPressed: ask,
              label: Text(l10n.sessionSubstituteAsk),
            ),
          ),
      ],
    );
  }
}
