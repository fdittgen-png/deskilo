// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the line that somebody left: frees the bookings that are still ahead, after a question that says how many and until when.
// Nothing is freed by itself.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../reservations/domain/reservation.dart';
import '../../../reservations/providers/free_bookings_provider.dart';
import '../../providers/event_providers.dart';

/// Offers to free the coming bookings of [memberId], called [name]. It shows nothing where there is none or where the reader may
/// not cancel the bookings of others.
class FreeBookingsButton extends ConsumerWidget {
  const FreeBookingsButton({super.key, required this.memberId, required this.name});

  final String memberId;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ahead = ref.watch(comingBookingsOfProvider(memberId)).value ?? const <Reservation>[]; // empty-ok: unread, nothing is offered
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
    final container = ProviderScope.containerOf(context, listen: false);
    final last = ref.read(appFormatProvider).date(ahead.last.startsAt);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(l10n.memberLeftFreeTitle),
        content: Text(l10n.memberLeftFreeBody(ahead.length, name, last)),
        actions: [
          TextButton(
            key: const ValueKey('member-left-free-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('member-left-free-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.memberLeftFree(ahead.length)),
          ),
        ],
      ),
    );
    if (sure != true) return;
    final (:freed, :kept) = await free.free(ahead);
    container.invalidate(comingBookingsOfProvider(memberId));
    if (!context.mounted) return;
    invalidateBookingData(ref);
    if (kept == 0) {
      AppSnack.success(context, l10n.memberLeftFreed(freed));
    } else {
      AppSnack.error(context, l10n.memberLeftFreedPartly(freed, kept));
    }
  }
}
