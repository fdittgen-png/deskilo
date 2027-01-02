// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the person's own calendar: every date of every business they are connected to, on the app's board, on the
// person's own clock. Each date wears its business's hue; the person narrows by business and by what a date is. A date is
// looked at in Me's peek, which opens it where it belongs. A meeting is the person's own, of no business: they draw one on a
// free time, carry it to another, and take that back.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/board/app_board.dart';
import '../../../core/ui/board/board_file.dart';
import '../../../core/ui/board/board_tools.dart';
import '../../../core/ui/board/board_words.dart';
import '../../../core/ui/board/board_zones.dart';
import '../../../core/ui/me_kit/me_business_date.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../money/presentation/pay_in_my_finances.dart';
import '../../sessions/presentation/class_directory_panel.dart';
import '../../workspace/providers/workspace_directory_providers.dart';
import '../application/me_meeting_commands.dart';
import '../domain/me_calendar.dart';
import '../domain/me_calendar_feed.dart';
import '../domain/me_functions.dart';
import '../providers/me_calendar_providers.dart';
import 'me_calendar_board.dart';
import 'me_calendar_feed_sheet.dart';
import 'me_calendar_filters.dart';
import 'me_calendar_item_peek.dart';
import 'me_calendar_style.dart';
import 'me_calendar_teaching.dart';
import 'me_meeting_form.dart';
import 'me_meeting_sheet.dart';

/// Opens the business [businessId] the person is a member of.
typedef OpenMeBusiness = Future<void> Function(BuildContext context, WidgetRef ref, String businessId);

class MeCalendarScreen extends ConsumerStatefulWidget {
  const MeCalendarScreen({super.key, required this.openBusiness, this.openRecord, this.day});

  final Future<void> Function(BuildContext, WidgetRef, MeCalendarItem)? openRecord;

  final OpenMeBusiness openBusiness;

  /// #4921 S8 -- the day its address names (`?day=`, the command bar): the calendar moves to it.
  final DateTime? day;

  @override
  ConsumerState<MeCalendarScreen> createState() => _MeCalendarScreenState();
}

class _MeCalendarScreenState extends ConsumerState<MeCalendarScreen> {
  static const _zone = PersonalZone();

  BoardController? _board;
  late final _editing = BoardEditing<MeCalendarItem>(apply: _apply, rules: [withinRights, notInThePast]);

  /// The businesses met on this visit: a chip stays while its business has nothing in the days shown.
  final _businesses = <String, String>{};
  String? _business;
  MeCalendarFilter? _kinds;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final day = widget.day;
    _board ??= BoardController(
      anchor: day == null ? _zone.wallOf(ref.read(realClockProvider).now()).day : Day.fromDate(day),
      period: WindowClass.of(context).atLeast(WindowClass.expanded) ? BoardPeriod.week : BoardPeriod.day,
      firstWeekday: weekStartOf(personalFormatOf(context)),
    )..addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(MeCalendarScreen old) {
    super.didUpdateWidget(old);
    // a new day of the address moves the calendar, the same one leaves the person's own moves alone
    if (widget.day case final day? when day != old.day) _board!.goTo(Day.fromDate(day));
  }

  @override
  void dispose() {
    _board?.dispose();
    _editing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, format = personalFormatOf(context), board = _board!, days = board.weeks;
    final MeCalendarPeriod period = (from: _zone.instantOf(days.first, 0), to: _zone.instantOf(days.last + 1, 0));
    final zones = ref.watch(meCalendarZonesProvider);
    // #4758 -- meetings and the calendar's export show unless the person hid them
    final meetings = ref.watch(meFunctionShownProvider(MeFunction.meetings));
    final feed = ref.watch(meFunctionShownProvider(MeFunction.calendarFeed));
    final read = ref.watch(meCalendarProvider(period)), known = read.value;
    if (known != null) _businesses.addAll(meCalendarBusinesses(known));
    final items = known == null
        ? null
        : [
            for (final item in meCalendarShown(known, _business, _kinds))
              if (meetings || item.kind != MeCalendarKind.meeting) 
                meBoardItem(
                  l10n,
                  format,
                  item,
                  zones: zones,
                  dateThere: businessDateWords(ref, l10n, format, item.businessId),
                ),
          ];
    return MePage(
      title: l10n.meCalendarTitle,
      moreKey: const ValueKey('me-calendar-more'),
      tools: [
        if (meetings)
          BoardTool.keyed(
            key: const ValueKey('me-calendar-new-meeting'),
            icon: Icons.group_add_outlined,
            label: l10n.meMeetingNew,
            onPressed: _newMeeting,
            place: BoardToolPlace.primary,
          ),
        ...meTeachingTools(context, ref),
        if (feed) ...[
          BoardTool.keyed(
            key: const ValueKey('me-calendar-download'),
            icon: Icons.download_outlined,
            label: l10n.meCalendarDownload,
            onPressed: items == null ? null : () => unawaited(_save(items)),
          ),
          BoardTool.keyed(
            key: const ValueKey('me-calendar-subscribe'),
            icon: Icons.event_repeat_outlined,
            label: l10n.meCalendarSubscribe,
            onPressed: () => showMeCalendarFeedSheet(context),
          ),
        ],
      ],
      child: AppBoard<MeCalendarItem>(
        key: const ValueKey('me-calendar'),
        controller: board,
        read: read,
        items: items,
        onRetry: () => ref.invalidate(meCalendarProvider(period)),
        zone: _zone,
        words: AppBoardWords.personal,
        // a person has no opening hours
        options: BoardOptions(firstWeekday: board.firstWeekday, shown: (from: 0, to: minutesPerDay)),
        editing: meetings ? _editing : null,
        // recorder-key-exempt: a data callback; the board names what was opened
        onOpen: (item) => _open(item.data),
        onNew: meetings ? _newMeeting : null,
        filters: MeCalendarFilters(
          businesses: _businesses,
          tests: ref.watch(myDevelopmentWorkspaceIdsProvider),
          offered: MeCalendarFilter.offered(known ?? const [], _kinds),
          business: _business,
          kinds: _kinds,
          onBusiness: (id) => setState(() => _business = id),
          onKinds: (kinds) => setState(() => _kinds = kinds),
        ),
      ),
    );
  }

  /// A new meeting on the day shown, from the button or the N key.
  Future<void> _newMeeting() async {
    final day = _board!.anchor;
    final set = await showMeMeetingForm(
      context,
      ref.read(meMeetingCommandsProvider),
      now: ref.read(realClockProvider).now,
      day: day.date,
    );
    if (set) ref.invalidate(meCalendarProvider);
  }

  /// A meeting drawn on a free time, or carried to another one.
  Future<ChangeResult<MeCalendarItem>> _apply(BoardChange<MeCalendarItem> change) async {
    final commands = ref.read(meMeetingCommandsProvider), clock = ref.read(realClockProvider);
    final l10n = context.l10n, to = change.after!, item = change.item?.data;
    final ChangeResult<MeCalendarItem> result;
    if (item == null) {
      final set = await showMeMeetingForm(context, commands, now: clock.now, span: (start: to.start, end: to.end));
      // the form said all there is to say, and a new meeting is taken back where it is opened
      result = set ? const Applied() : const Declined();
    } else {
      final saved = await commands.moveTo(item.id, to.start, to.end, now: clock.now());
      result = meMovedResult(l10n, change, saved);
      // another device changed it: the calendar shows what stands
      if (mounted && saved?.outcome == MeMeetingSaved.changedMeanwhile) ref.invalidate(meCalendarProvider);
    }
    if (mounted && result is Applied) ref.invalidate(meCalendarProvider);
    return result;
  }

  /// The dates on screen as a calendar file: it stays with the person. Requests and decisions stay out, as in the file
  /// other calendars subscribe to: they are nothing to keep free.
  Future<void> _save(List<BoardItem<MeCalendarItem>> items) {
    final days = _board!.range, l10n = context.l10n, format = personalFormatOf(context), zones = ref.read(meCalendarZonesProvider);
    return saveBoardFile(
      context,
      ref,
      events: eventsOf(
        // drawn anew without the date chosen for a business: it is true on the day the file is saved only
        [
          for (final item in items)
            if (!item.data.kind.onRequest) meBoardItem(l10n, format, item.data, zones: zones),
        ],
        days: days,
        zone: _zone,
        uid: (item) => meCalendarUid(item.data),
        place: (item) => [?item.data.place, item.data.business].join(', '),
      ),
      from: days.first,
      name: l10n.meCalendarTitle,
    );
  }

  Future<void> _open(MeCalendarItem item) async {
    if (item.kind == MeCalendarKind.meeting) return showMeMeetingSheet(context, item.id);
    // #4921 S9 -- seen in Me's peek, as every Me item is; a class to come is changed or left there
    final ahead = item.kind == MeCalendarKind.attendedClass && item.at.isAfter(ref.read(nowOfProvider)(item.businessId));
    await MePeek.show<void>(
      context,
      builder: (_) => ahead
          ? ClassDirectoryPanel(booking: item.id)
          : MeCalendarItemPeek(item: item, onOpen: _whereItOpens(item)),
    );
    if (ahead && mounted) ref.invalidate(meCalendarProvider);
  }

  /// Where the peek's button leads; null for a class taken, which has no page of its own.
  VoidCallback? _whereItOpens(MeCalendarItem item) {
    final record = widget.openRecord;
    if (item.kind == MeCalendarKind.attendedClass || item.kind == MeCalendarKind.teaching && record == null) return null;
    if (item.kind.received) {
      if (record != null) return () => unawaited(record(context, ref, item));
      return () => payInMyFinances(
        ProviderScope.containerOf(context, listen: false),
        GoRouter.of(context),
        workspaceId: item.businessId,
        atHome: true,
      );
    }
    if (!item.member) return null;
    return () => unawaited(
      record == null ? widget.openBusiness(context, ref, item.businessId) : record(context, ref, item),
    );
  }
}
