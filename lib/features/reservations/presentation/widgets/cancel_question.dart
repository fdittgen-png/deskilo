// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one question before a booking is cancelled: whose it is when it is somebody else's, its day, its times and its place.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../domain/reservation.dart';
import '../seat_tap/seat_tap_features.dart';

/// "Cancel Ines, Wed 30 Dec, 08:00–12:00, S11?" for somebody else's booking [r], the same without a name for one's own. A
/// name or a place that is not known here is left out.
String cancelQuestion(BuildContext context, WidgetRef ref, Reservation r) {
  final format = businessClockFormatOf(context);
  final mine = r.memberId == ref.read(myMemberProvider).value?.id;
  final name = mine ? null : ref.read(memberNamesProvider).shownRead(keep: ref.read(keepsShownPeopleProvider)).value?[r.memberId];
  final places = ref.read(targetNamesProvider).value;
  final place = places?[r.seatId ?? r.deskId ?? r.officeId ?? r.levelId];
  return context.l10n.reservationCancelQuestion([
    if (name != null && name.isNotEmpty) name,
    format.dates(DateShape.weekdayMonthDay).format(format.wall(r.startsAt)),
    '${format.time(r.startsAt)}–${format.time(r.endsAt)}',
    if (place != null && place.isNotEmpty) place,
  ].join(', '));
}
