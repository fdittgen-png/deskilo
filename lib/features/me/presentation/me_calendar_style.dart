// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- how a date of the person's calendar is said, on the phone and at the desk: its group, its words, and the
// dates the filters leave.
import 'package:flutter/material.dart';

import '../../../core/calendar/calendar_item.dart' show CalendarGroup;
import '../../../core/calendar/class_role.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/period_words.dart';
import '../../../core/i18n/site_time_text.dart';
import '../../../core/ui/calendar/calendar_group_style.dart';
import '../../../l10n/app_localizations.dart';
import '../../events/domain/workspace_event.dart';
import '../../events/presentation/event_labels.dart';
import '../domain/me_calendar.dart';

/// What the calendar is narrowed to beside a business: the three groups a business's calendar has, and the projects.
enum MeCalendarFilter {
  bookings(CalendarGroup.bookings),
  activity(CalendarGroup.activity),
  money(CalendarGroup.money),
  projects(CalendarGroup.bookings);

  const MeCalendarFilter(this.group);

  /// The group whose colour it wears.
  final CalendarGroup group;

  /// The filter that leaves a date of [kind].
  static MeCalendarFilter of(MeCalendarKind kind) => kind == MeCalendarKind.project
      ? projects
      : values.firstWhere((f) => f.group == _groupOf(kind));

  /// The filters offered over [items]: the projects while there is one, or while the calendar is narrowed to them.
  static List<MeCalendarFilter> offered(List<MeCalendarItem> items, MeCalendarFilter? chosen) => [
    for (final f in values)
      if (f != projects || chosen == projects || items.any((i) => i.kind == MeCalendarKind.project)) f,
  ];

  /// Its name on the chip.
  String label(AppLocalizations l10n) => this == projects ? l10n.projectsMenu : calendarGroupLabel(l10n, group);

  /// What it shows that the calendar leaves out without a choice, as the help line of its chip; null when nothing.
  String? help(AppLocalizations l10n) => this == activity ? l10n.meCalendarActivityHelp : null;

  /// Its glyph on the chip.
  IconData get icon => this == projects ? meDateIcon(MeCalendarKind.project) : calendarGroupIcon(group);
}

/// The group a kind of date belongs to: the same three as a business's calendar.
CalendarGroup _groupOf(MeCalendarKind kind) => switch (kind) {
  MeCalendarKind.booking ||
  MeCalendarKind.attendedClass ||
  MeCalendarKind.teaching ||
  MeCalendarKind.project => CalendarGroup.bookings,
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
  MeCalendarKind.project => Icons.work_outline,
  _ => calendarGroupIcon(_groupOf(kind)),
};

/// What a kind of date is called; a kind this app does not know has no words.
String _meCalendarKindLabel(AppLocalizations l10n, MeCalendarKind kind) =>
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
      MeCalendarKind.project => l10n.projectsKindProject,
      MeCalendarKind.unknown => '',
    };

/// What [item] is called: its kind, and for a class the person leads whether they teach or organise it.
String meCalendarItemKind(AppLocalizations l10n, MeCalendarItem item) =>
    item.kind == MeCalendarKind.teaching && item.role == ClassRole.organiser
        ? l10n.meCalendarKindOrganising
        : _meCalendarKindLabel(l10n, item.kind);

/// When [item] is on its day: its hour, or for an all-day item which day of a project it is.
String meCalendarTimeOf(AppLocalizations l10n, AppFormat format, MeCalendarItem item) => !item.allDay
    ? format.time(item.at)
    : switch (item.projectDate) {
        MeProjectDate.first => l10n.bookPeriodsFrom,
        MeProjectDate.last => l10n.bookPeriodsTo,
        MeProjectDate.entry || null => l10n.meCalendarAllDay,
      };

/// What a date is called on the calendar: a request or a decision by what it is about, any other by its title, or by its
/// kind when it has none.
String meCalendarTitleOf(AppLocalizations l10n, MeCalendarItem item) {
  if (item.kind.onRequest) return _requestWords(l10n, item);
  final title = item.kind.received ? _documentTitle(l10n, item) : item.title;
  return title.isEmpty ? meCalendarItemKind(l10n, item) : title;
}

/// The title of a document the person received: the month it covers in words. A sale whose title is only its day is called
/// by its number, because the date stands in the calendar already.
String _documentTitle(AppLocalizations l10n, MeCalendarItem item) =>
    isoDayText.hasMatch(item.title) ? item.number ?? '' : monthInWords(l10n.localeName, item.title) ?? item.title;

/// A request or a decision in words: what it is about and how it stands. What this app has no word for is called by its
/// kind; a title the server may send with it is never shown, because it was made of codes once.
String _requestWords(AppLocalizations l10n, MeCalendarItem item) {
  final about = item.about;
  if (about == null || about == EventType.unknown) return meCalendarItemKind(l10n, item);
  final what = eventTypeLabel(l10n, about);
  return switch (EventStatus.fromDb(item.state)) {
    EventStatus.pending => l10n.meCalendarRequestWaiting(what),
    EventStatus.confirmed => l10n.meCalendarRequestAccepted(what),
    EventStatus.rejected => l10n.meCalendarRequestRefused(what),
    EventStatus.expired => l10n.meCalendarRequestExpired(what),
    EventStatus.withdrawn => l10n.meCalendarRequestWithdrawn(what),
    EventStatus.applied || EventStatus.unknown => what,
  };
}

/// The businesses of [items] by id, in the order they first come (a date of no business names none).
Map<String, String> meCalendarBusinesses(List<MeCalendarItem> items) => {
  for (final i in items)
    if (i.businessId.isNotEmpty) i.businessId: i.business,
};

/// The dates of [items] the business [business] and the filter [filter] leave (null: all). Requests and decisions show
/// under [MeCalendarFilter.activity] only: whoever books often has one more for every booking, and they would fill the
/// month.
List<MeCalendarItem> meCalendarShown(
  List<MeCalendarItem> items,
  String? business,
  MeCalendarFilter? filter,
) => [
  for (final i in items)
    if ((business == null || i.businessId == business) &&
        (filter == null ? !i.kind.onRequest : MeCalendarFilter.of(i.kind) == filter))
      i,
];

/// #5224 -- what a date of a business on another clock adds: its time there ("1:00 PM – 9:00 PM in New York"); null
/// when that business keeps the person's clock, and for an all-day item, which is no hour.
String? meCalendarSiteTimeText(AppLocalizations l10n, AppFormat format, MeCalendarItem item, Map<String, String> zones) {
  if (item.allDay) return null;
  return siteTimeText(l10n, format, item.at, item.until, zones[item.businessId]);
}

/// The number and the amount of a document the person received; on a due day what is still to pay, or that nothing is. Null
/// for any other date.
String? meCalendarDocumentText(AppLocalizations l10n, AppFormat format, MeCalendarItem item) {
  final number = item.number, amount = item.amountMinor;
  if (number == null) return null;
  final money = amount == null ? null : format.moneyNamed(item.currency ?? '').formatMinor(amount);
  return switch (item.dueStands) {
    MeInvoiceDue.waiting => l10n.meCalendarDueWaits(number),
    MeInvoiceDue.settled => l10n.meCalendarDueSettled(number),
    MeInvoiceDue.toPay when money != null => l10n.meCalendarDueToPay(number, money),
    _ => money == null ? null : l10n.meCalendarInvoiceLine(number, money),
  };
}
