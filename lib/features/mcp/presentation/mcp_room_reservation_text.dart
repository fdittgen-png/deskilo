// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a room reservation an assistant asks for, on the screen where its person confirms it.
import 'package:flutter/material.dart' show DateUtils;

import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/room_reservation_target_from_json.dart';

/// When [asked] is for and what for, one line each. The server names the times as the business's wall clock shows them, so
/// the person reads the same hours as in the planner, wherever their phone is.
String roomReservationText(AppLocalizations l10n, AppFormat format, RoomReservationTarget asked) {
  String at(DateTime wall) => '${format.calendarDay(wall)} ${format.wallTime(wall)}';
  return [
    if ((asked.starts, asked.ends) case (final starts?, final ends?))
      if (DateUtils.isSameDay(starts, ends))
        '${at(starts)}–${format.wallTime(ends)}'
      else
        '${at(starts)} – ${at(ends)}',
    ?switch (asked.purpose) {
      RoomAskedFor.business => l10n.mcpConfirmRoomForBusiness,
      RoomAskedFor.ownWork => l10n.mcpConfirmRoomOwnWork,
      null => null,
    },
    if (asked.price case final price?) l10n.mcpConfirmRoomPrice(format.money(price.minor, currency: price.currency)),
    if (asked.note.isNotEmpty) asked.note,
  ].join('\n');
}
