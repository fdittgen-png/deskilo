// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the line that somebody left: frees the bookings that are still ahead, after a question that says how many and until when.
// Nothing is freed by itself.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/invalidation_map.dart' show bookingMutationTables;
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/reservation.dart';
import '../../providers/free_bookings_provider.dart';

/// Offers to free the coming bookings of [memberId], called [name]. It shows nothing where there is none or where the reader may
/// not cancel the bookings of others.
class FreeBookingsButton extends ConsumerWidget {
  const FreeBookingsButton({super.key, required this.memberId, required this.name});

  final String memberId;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ahead = ref.watch(comingBookingsOfProvider(memberId)).settled ?? const <Reservation>[]; // empty-ok: unread, nothing is offered
    if (ahead.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: ValueKey('member-left-free-$memberId'),
        icon: const Icon(Icons.event_available_outlined),
        label: Text(context.l10n.memberLeftFree(ahead.length)),
        onPressed: () => unawaited(_ask(context, ref, ahead)),
      ),
    );
  }

  /// Asks, frees what was asked about, and says how many were freed and how many were not.
  Future<void> _ask(BuildContext context, WidgetRef ref, List<Reservation> ahead) async {
    final l10n = context.l10n;
    final free = ref.read(freeBookingsProvider);
    final last = ref.read(appFormatProvider).date(ahead.last.startsAt);
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (_) => FreeBookingsQuestion(count: ahead.length, name: name, last: last),
    );
    if (sure != true) return;
    final (:freed, :kept) = await free.free(ahead);
    if (!context.mounted) return;
    unawaited(savedTo(ref, bookingMutationTables));
    if (kept == 0) {
      AppSnack.success(context, l10n.memberLeftFreed(freed));
    } else {
      AppSnack.error(context, l10n.memberLeftFreedPartly(freed, kept));
    }
  }
}

/// The question before the bookings are freed: how many they are and the day of the last one. Answers true for yes.
class FreeBookingsQuestion extends StatelessWidget {
  const FreeBookingsQuestion({super.key, required this.count, required this.name, required this.last});

  final int count;

  /// Who left.
  final String name;

  /// The day of the last booking, as it is written.
  final String last;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.memberLeftFreeTitle),
      content: Text(l10n.memberLeftFreeBody(count, name, last)),
      actions: [
        TextButton(
          key: const ValueKey('member-left-free-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('member-left-free-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.memberLeftFree(count)),
        ),
      ],
    );
  }
}
