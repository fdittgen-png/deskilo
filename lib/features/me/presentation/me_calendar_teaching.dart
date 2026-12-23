// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What somebody who teaches opens from their own calendar: the rooms they reserve and the statements of their fees.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../sessions/providers/session_fee_providers.dart' show myFeesOfferedProvider;
import '../../sessions/providers/session_room_reservation_providers.dart' show mayReserveOwnRoomsProvider;

/// The buttons of the calendar in Me for a person who teaches; it takes no room for anybody else.
class MeCalendarTeaching extends ConsumerWidget {
  /// The buttons, each shown only while its page has something for this person.
  const MeCalendarTeaching({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      // a practitioner reserves rooms from the page they read their own week on
      if (ref.watch(mayReserveOwnRoomsProvider))
        IconButton(
          key: const ValueKey('me-calendar-my-rooms'),
          tooltip: context.l10n.sessionMyRoomsTitle,
          icon: const Icon(Icons.meeting_room_outlined),
          onPressed: () => unawaited(context.push(Routes.sessionMyRooms)),
        ),
      // and a freelance teacher reads there what the sessions of a month earned them
      if (ref.watch(myFeesOfferedProvider))
        IconButton(
          key: const ValueKey('me-calendar-my-fees'),
          tooltip: context.l10n.mySessionFeesTitle,
          icon: const Icon(Icons.request_quote_outlined),
          onPressed: () => unawaited(context.push(Routes.sessionMyFees)),
        ),
    ],
  );
}
