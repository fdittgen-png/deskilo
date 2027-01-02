// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one question before a booking is cancelled: whose it is when it is somebody else's, its day, its times and its place.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../application/change_reservation.dart';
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

/// Asks what to cancel: this booking, or when it repeats also those after it. It answers with the [CancelScope].
class CancelScopeQuestion extends StatelessWidget {
  /// Asks [question].
  const CancelScopeQuestion({super.key, required this.question, required this.repeats});

  /// The words that name the booking.
  final String question;

  /// Whether the dates after this one can be cancelled with it.
  final bool repeats;

  /// Asks before [r] is cancelled, with its day, its times and its place, and hears what to cancel; null when the person
  /// keeps it. With [repeats] the dates after it can go with it.
  static Future<CancelScope?> ask(BuildContext context, WidgetRef ref, Reservation r, {required bool repeats}) {
    final question = cancelQuestion(context, ref, r);
    return showTask<CancelScope>(
      context,
      size: TaskSize.short,
      builder: (_) => CancelScopeQuestion(question: question, repeats: repeats),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(title: Text(question, key: const ValueKey('reservation-cancel-question'))),
          ListTile(
            key: const ValueKey('reservation-detail-sheet-plan-cancel-reservation-button'),
            leading: const Icon(Icons.event_busy_outlined),
            title: Text(repeats ? l10n.calendarCancelOccurrence : l10n.planCancelReservationButton),
            onTap: () => Navigator.of(context).pop(CancelScope.thisOne),
          ),
          if (repeats)
            ListTile(
              key: const ValueKey('reservation-detail-sheet-calendar-cancel-following'),
              leading: const Icon(Icons.fast_forward_outlined),
              title: Text(l10n.calendarCancelFollowing),
              onTap: () => Navigator.of(context).pop(CancelScope.thisAndFollowing),
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }
}
