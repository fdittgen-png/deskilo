// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the sheet of an entry somebody booked sessions of says, before the save, what becomes of them: the
// booked sessions ahead keep their time and place (session_entry_save keeps every booked session; moving or cancelling
// one with a message to its people is not offered here).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../providers/session_providers.dart';

/// Says how many booked sessions of [entryId] ahead keep their time and place; nothing when none is booked, or while
/// the count is read.
class TimetableBookedNote extends ConsumerWidget {
  const TimetableBookedNote({super.key, required this.workspaceId, required this.entryId});

  final String workspaceId;
  final String entryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final booked = ref.watch(sessionTimetableBookedAheadProvider((workspaceId: workspaceId, entryId: entryId)));
    return switch (booked) {
      AsyncData(:final value) when value > 0 => ListTile(
        key: const ValueKey('session-timetable-booked-kept'),
        leading: const Icon(Icons.event_available_outlined),
        title: Text(context.l10n.sessionTimetableBookedKept(value)),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
