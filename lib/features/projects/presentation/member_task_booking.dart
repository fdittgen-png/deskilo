// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The booking of a place under an event of a member on the page Time, and taking out an event they made of it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/member_time.dart';
import '../domain/project_booking.dart';
import '../providers/member_time_providers.dart';
import '../providers/project_places.dart';
import 'member_time_form.dart' show memberTimeTables;
import 'member_time_words.dart';
import 'project_booking_line.dart';
import 'project_entry_card.dart' show confirmEntryRemoval, projectBookingOpener;

/// How far the [booking] of the event [task] is, and the way to take the event out where the member made it.
class MemberTaskBooking extends ConsumerStatefulWidget {
  const MemberTaskBooking({super.key, required this.task, required this.booking});

  final MemberTask task;
  final ProjectBooking booking;

  @override
  ConsumerState<MemberTaskBooking> createState() => _MemberTaskBookingState();
}

class _MemberTaskBookingState extends ConsumerState<MemberTaskBooking> {
  bool _busy = false;

  /// Takes the event out once the member agreed; its booking is offered to the projects again.
  Future<void> _remove() async {
    final w = ref.read(currentWorkspaceProvider).settled?.id;
    if (_busy || w == null) return;
    final open = projectBookingOpener(ref, widget.booking);
    if (!await confirmEntryRemoval(context, booking: widget.booking, open: open) || !mounted) return;
    setState(() => _busy = true);
    final l10n = context.l10n;
    try {
      final problem = await guardSave(
        domain: 'projects',
        message: 'member event remove failed',
        action: () => ref.read(memberTimeActionsProvider).removeTask(w, widget.task),
        problem: (e) => memberTimeFailureText(l10n, e),
      );
      if (!mounted) return;
      if (problem != null) AppSnack.error(context, problem);
      ref.read(projectPlacesProvider)?.readAgain(ref);
      await savedTo(ref, memberTimeTables);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ProjectBookingLine(booking: widget.booking),
      if (widget.task.removable)
        TextButton(
          key: ValueKey('member-task-remove-${widget.task.id}'),
          onPressed: _busy ? null : () => unawaited(_remove()),
          child: Text(context.l10n.projectsRemove),
        ),
    ],
  );
}
