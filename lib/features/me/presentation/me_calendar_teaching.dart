// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What somebody who works for the business opens from their own calendar: their time away, and for a teacher the rooms
// they reserve and the statements of their fees.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/ui/board/board_tools.dart';
import '../../sessions/providers/member_absence_providers.dart' show absencesOnProvider;
import '../../sessions/providers/session_fee_providers.dart' show myFeesOfferedProvider;
import '../../sessions/providers/session_room_reservation_providers.dart' show mayReserveOwnRoomsProvider;

/// The tools the calendar in Me has for a person who works for the business, each only while its page has something for
/// them.
List<BoardTool> meTeachingTools(BuildContext context, WidgetRef ref) => [
  // time away is asked for and reported here, also where the business has no classes
  if (ref.watch(absencesOnProvider))
    BoardTool.keyed(
      key: const ValueKey('me-calendar-absences'),
      icon: Icons.event_busy_outlined,
      label: context.l10n.absenceMine,
      onPressed: () => unawaited(context.push(Routes.myAbsences)),
    ),
  // a practitioner reserves rooms from the page they read their own week on
  if (ref.watch(mayReserveOwnRoomsProvider))
    BoardTool.keyed(
      key: const ValueKey('me-calendar-my-rooms'),
      icon: Icons.meeting_room_outlined,
      label: context.l10n.sessionMyRoomsTitle,
      onPressed: () => unawaited(context.push(Routes.sessionMyRooms)),
    ),
  // and a freelance teacher reads there what the sessions of a month earned them
  if (ref.watch(myFeesOfferedProvider))
    BoardTool.keyed(
      key: const ValueKey('me-calendar-my-fees'),
      icon: Icons.request_quote_outlined,
      label: context.l10n.mySessionFeesTitle,
      onPressed: () => unawaited(context.push(Routes.sessionMyFees)),
    ),
];
