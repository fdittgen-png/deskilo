// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- how a date of the person's calendar is drawn, on the phone and at the desk: its group, its words, its
// business's colour, and the dates the filters leave.
import 'package:flutter/material.dart';

import '../../../core/calendar/calendar_item.dart' show CalendarGroup;
import '../../../core/i18n/app_format.dart';
import '../../../core/time/personal_day.dart';
import '../../../core/ui/calendar/calendar_group_style.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/me_calendar.dart';
import '../domain/me_calendar_zone.dart';
import 'kit/me_tokens.dart';

/// How strongly a date is tinted by its business's colour.
const meCalendarTint = 0.15;

/// The group a kind of date belongs to: the same three as a business's calendar.
CalendarGroup meCalendarGroupOf(MeCalendarKind kind) => switch (kind) {
  MeCalendarKind.booking ||
  MeCalendarKind.attendedClass ||
  MeCalendarKind.teaching => CalendarGroup.bookings,
  MeCalendarKind.invoice ||
  MeCalendarKind.invoiceDue ||
  MeCalendarKind.reminder => CalendarGroup.money,
  MeCalendarKind.request ||
  MeCalendarKind.decision ||
  MeCalendarKind.meeting ||
  MeCalendarKind.unknown => CalendarGroup.activity,
};

IconData meDateIcon(MeCalendarKind kind) => switch (kind) {
  MeCalendarKind.attendedClass => Icons.self_improvement,
  MeCalendarKind.teaching => Icons.school_outlined,
  MeCalendarKind.meeting => Icons.groups_outlined,
  _ => calendarGroupIcon(meCalendarGroupOf(kind)),
};

/// What a kind of date is called; a kind this app does not know has no words.
String meCalendarKindLabel(AppLocalizations l10n, MeCalendarKind kind) =>
    switch (kind) {
      MeCalendarKind.booking => l10n.wordingSurfaceBooking,
      MeCalendarKind.attendedClass => l10n.meCalendarKindClass,
      MeCalendarKind.teaching => l10n.meCalendarKindTeaching,
      MeCalendarKind.request => l10n.meCalendarKindRequest,
      MeCalendarKind.decision => l10n.meCalendarKindDecision,
      MeCalendarKind.invoice => l10n.meCalendarKindInvoice,
      MeCalendarKind.invoiceDue => l10n.meCalendarKindInvoiceDue,
      MeCalendarKind.reminder => l10n.meCalendarKindReminder,
      MeCalendarKind.meeting => l10n.meCalendarKindMeeting,
      MeCalendarKind.unknown => '',
    };

/// What a date is called on the calendar: its title, or its kind when it has none.
String meCalendarTitleOf(AppLocalizations l10n, MeCalendarItem item) =>
    item.title.isEmpty ? meCalendarKindLabel(l10n, item.kind) : item.title;

/// A business's colour on the calendar: its Me hue (#4921), the same for a business on every Me surface and device,
/// whatever the order its dates come in.
Color meCalendarBusinessColor(BuildContext context, String businessId) =>
    MeTokens.of(context).sourceHueOf(businessId);

/// The businesses of [items] by id, in the order they first come (a date of no business names none).
Map<String, String> meCalendarBusinesses(List<MeCalendarItem> items) => {
  for (final i in items)
    if (i.businessId.isNotEmpty) i.businessId: i.business,
};

/// The dates of [items] the business [business] and the group [group] leave (null: all).
List<MeCalendarItem> meCalendarShown(
  List<MeCalendarItem> items,
  String? business,
  CalendarGroup? group,
) => [
  for (final i in items)
    if ((business == null || i.businessId == business) &&
        (group == null || meCalendarGroupOf(i.kind) == group))
      i,
];

/// #5224 -- what a date of a business on another clock adds: its time there ("1:00 PM – 9:00 PM in New York"); null
/// when that business keeps the person's clock.
String? meCalendarSiteTimeText(AppLocalizations l10n, AppFormat format, MeCalendarItem item, Map<String, String> zones) {
  final site = meSiteTime(item.at, item.until, zones[item.businessId]);
  if (site == null) return null;
  final until = site.until;
  final times = until == null ? format.time(site.from) : '${format.time(site.from)} – ${format.time(until)}';
  return l10n.meCalendarSiteTime(times, site.place);
}

/// #5224 -- a date read out whole: its day, its hours on the person's clock, what it is, its business, and its time
/// on its business's clock when that differs.
String meCalendarSpokenLabel(AppLocalizations l10n, AppFormat format, MeCalendarItem item, String? siteTime) {
  final until = item.until;
  return [
    format.dates(DateShape.weekdayDate).format(deviceWall(item.at)),
    if (until == null) format.time(item.at) else '${format.time(item.at)} – ${format.time(until)}',
    meCalendarTitleOf(l10n, item),
    if (item.business.isNotEmpty) item.business,
    ?siteTime,
  ].join(', ');
}
