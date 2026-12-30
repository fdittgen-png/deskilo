// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The person's dates as entries of a board, and what moving one does. Only a meeting they organise moves here: every
// other date belongs to a business, and is changed there.
import 'package:schedule_board/schedule_board.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/ui/board/board_zones.dart';
import '../../../l10n/app_localizations.dart';
import '../application/me_meeting_commands.dart';
import '../domain/me_calendar.dart';
import 'me_calendar_style.dart';

/// [item] on the person's own clock. A date without an hour or an end is a whole day; the detail says which day of a
/// project it is, its business, what the person does in a class they lead, the business's time where it keeps another
/// clock ([zones]), a document's number and amount, and the date chosen for the business where it is another ([dateThere]).
BoardItem<MeCalendarItem> meBoardItem(
  AppLocalizations l10n,
  AppFormat format,
  MeCalendarItem item, {
  Map<String, String> zones = const {},
  String? dateThere,
}) {
  const zone = PersonalZone();
  final until = item.until, day = Day.fromDate(item.shownOn);
  return BoardItem(
    id: item.key,
    title: meCalendarTitleOf(l10n, item),
    detail: [
      if (item.projectDate case MeProjectDate.first || MeProjectDate.last) meCalendarTimeOf(l10n, format, item),
      ?item.place,
      if (item.business.isNotEmpty) item.business,
      if (item.role != null || item.kind == MeCalendarKind.project) meCalendarItemKind(l10n, item),
      ?meCalendarSiteTimeText(l10n, format, item, zones),
      ?item.billedAs,
      ?meCalendarDocumentText(l10n, format, item),
      ?dateThere,
    ].join(', '),
    placement: until == null || item.allDay
        ? Placement(start: zone.instantOf(day, 0), end: zone.instantOf(day + 1, 0), allDay: true)
        : Placement(start: item.at, end: until),
    data: item,
    status: switch (item.standing) {
      MeCalendarStanding.settled => ItemStatus.confirmed,
      MeCalendarStanding.open => ItemStatus.waiting,
      MeCalendarStanding.calledOff => ItemStatus.cancelled,
    },
    tone: item.businessId,
    acts: item.mine ? const {ItemAct.move, ItemAct.resize} : const {},
  );
}

/// What the board says of a meeting's save.
ChangeResult<MeCalendarItem> meMovedResult(
  AppLocalizations l10n,
  BoardChange<MeCalendarItem> change,
  MeMeetingSaveResult? saved,
) => switch (saved?.outcome) {
  null => Refused(words: l10n.meMeetingMoveNotYours),
  MeMeetingSaved.saved => Applied(undo: change.inverse),
  MeMeetingSaved.past => const Refused(issue: BoardIssue.past),
  MeMeetingSaved.gone => Refused(words: l10n.meMeetingGone),
  MeMeetingSaved.changedMeanwhile => Refused(words: l10n.meMeetingChangedMeanwhile),
  _ => Refused(words: l10n.meMeetingSaveFailed),
};
