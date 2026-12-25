// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a booking holds and where it stands, in signs and words: the same on My reservations, on Today, in the calendars and
// in what is exported from them.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/my_reservations.dart';
import '../../domain/reservation.dart';

/// A day of the workspace's calendar, already a wall date: formatted as
/// it is, never shifted by another zone.
String myReservationDay(AppFormat format, DateTime day) =>
    format.dates(DateShape.weekdayMonthDay).format(day);

/// The icon of what a booking holds (#2554 C2 reuses it on the Overview).
IconData myReservationKindIcon(MyReservationPlaceKind kind) => switch (kind) {
  MyReservationPlaceKind.seat => Icons.chair_outlined,
  MyReservationPlaceKind.desk => Icons.desk_outlined,
  MyReservationPlaceKind.office => Icons.meeting_room_outlined,
  MyReservationPlaceKind.level => Icons.layers_outlined,
  MyReservationPlaceKind.other => Icons.place_outlined,
};

/// What a booking holds, in words.
String myReservationKindWords(
  AppLocalizations l10n,
  MyReservationPlaceKind kind,
) => switch (kind) {
  MyReservationPlaceKind.seat => l10n.myReservationsKindSeat,
  MyReservationPlaceKind.desk => l10n.myReservationsKindDesk,
  MyReservationPlaceKind.office => l10n.myReservationsKindOffice,
  MyReservationPlaceKind.level => l10n.myReservationsKindLevel,
  // A kind this version does not know has no word: the row shows its label.
  MyReservationPlaceKind.other => '',
};

/// Where a booking stands, in words.
String myReservationStatusWords(
  AppLocalizations l10n,
  ReservationStatus status, {
  bool waiting = false,
}) => switch (status) {
  // a decision is pending on it: it is not simply reserved
  ReservationStatus.reserved when waiting => l10n.eventOutcomePending,
  ReservationStatus.reserved => l10n.myReservationsStatusReserved,
  ReservationStatus.checkedIn => l10n.myReservationsStatusCheckedIn,
  ReservationStatus.completed => l10n.myReservationsStatusCompleted,
  ReservationStatus.cancelled => l10n.myReservationsStatusCancelled,
  ReservationStatus.released => l10n.myReservationsStatusReleased,
};
