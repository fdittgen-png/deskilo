// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A board's entries as a calendar file, which Apple Calendar, the iPhone, Outlook and Google Calendar import: what is on
// screen is what the file holds.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../calendar/calendar_uid.dart';
import '../../files/file_delivery.dart';
import '../../files/file_delivery_notice.dart';
import '../../time/clock.dart';

/// Hands out [events], which the package's `eventsOf` makes of a board's entries, each under its [calendarUid]. [from] is
/// the first day they are of, and [name] what a calendar made from the file is called.
Future<void> saveBoardFile(
  BuildContext context,
  WidgetRef ref, {
  required List<ICalEvent> events,
  required Day from,
  required String name,
}) async {
  final text = writeICalendar(events, productId: calendarProductId, stamp: ref.read(realClockProvider).now(), name: name);
  final delivery = await deliverFile(context, ref, bytes: utf8.encode(text), fileName: 'calendar-${from.iso}.ics');
  if (context.mounted) announceFileDelivery(context, delivery);
}
