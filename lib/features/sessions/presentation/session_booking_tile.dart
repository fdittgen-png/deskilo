// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class of the booking page as its card on a phone, and how the page knows a class is joined.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../domain/session_booking.dart';
import '../domain/session_join_requests.dart';
import 'session_booking_act.dart';

/// How a class is joined for the person: asked for ([onRequest]) or booked, and their latest request for it.
typedef ClassJoin = ({bool onRequest, JoinRequest? request});

/// A class as a card on a phone: what, when, where and with whom, and where it stands for the person. Its act follows the
/// card (the table's cardAction): a wide one (leave the waiting list) never squeezes the words.
class SessionBookingTile extends StatelessWidget {
  const SessionBookingTile({required this.session, required this.mine, this.teacher, this.join, this.price, super.key});

  final BookableSession session;
  final MySessionBooking? mine;

  /// The names of who leads the class, as far as the person may see them; null when nobody is named.
  final String? teacher;

  /// How the class is joined, where it is joined on request.
  final ClassJoin? join;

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
