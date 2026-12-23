// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Under the times of a new booking: who has the seat next that day, and from when. A tap opens that booking.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../domain/reservation.dart';
import '../seat_tap/seat_tap_features.dart' show memberNamesProvider;

/// "From 12:00: Ines", which opens the booking [next]; "The seat is reserved from 12:00." for a reader who is not shown
/// the name, or when only the end [cap] of the stay is known. Nothing when neither is.
class NextBookingLine extends ConsumerWidget {
  const NextBookingLine({super.key, required this.next, required this.cap, required this.onOpen});

  final Reservation? next;
  final DateTime? cap;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = next?.startsAt ?? cap;
    if (at == null) return const SizedBox.shrink();
    final from = ref.watch(appFormatProvider).time(at);
    final name = ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value?[next?.memberId] ?? '';
    if (name.isEmpty) {
      return Text(context.l10n.planCappedByNext(from), style: Theme.of(context).textTheme.bodySmall);
    }
    return ListTile(
      key: const ValueKey('booking-sheet-next-booking'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_seat_outlined),
      title: Text(context.l10n.bookingNextFrom(from, name)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        onOpen?.call();
        // the booking opens once this sheet has gone
        Navigator.of(context).pop();
      },
    );
  }
}
