// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #818, #4735 -- a calendar group's colour and name, the same on every calendar: the grid's marker, the strip's dot
// and the row's icon, in a workspace's calendar and in the person's own.
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../calendar/calendar_item.dart';

/// #818 — the group's colour, the same on the grid marker and the row.
Color calendarGroupColor(ColorScheme scheme, CalendarGroup group) =>
    switch (group) {
      CalendarGroup.bookings => scheme.primary,
      CalendarGroup.activity => scheme.tertiary,
      CalendarGroup.money => scheme.secondary,
    };

String calendarGroupLabel(AppLocalizations l10n, CalendarGroup group) =>
    switch (group) {
      CalendarGroup.bookings =>
        l10n.calendarGroupBookings,
      CalendarGroup.activity =>
        l10n.calendarGroupActivity,
      CalendarGroup.money => l10n.calendarGroupMoney,
    };

/// #4735 — a group's icon, where a date is drawn by its group rather than its kind.
IconData calendarGroupIcon(CalendarGroup group) => switch (group) {
  CalendarGroup.bookings => Icons.event_seat_outlined,
  CalendarGroup.activity => Icons.notifications_none,
  CalendarGroup.money => Icons.receipt_long_outlined,
};
