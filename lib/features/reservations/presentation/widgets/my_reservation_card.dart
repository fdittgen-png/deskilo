// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2553 C3 -- one row of My reservations: its times on its workspace's own
// wall clock (the zone named when it is not the device's), and View,
// Check in and Cancel, each asked of the host the row was read from --
// never the selected workspace's. A refused action says the host's reason
// on the row with Try again; the row stays as it was until its host says
// otherwise. View reads the booking again from its host.
//
// C4: the #2551 card (radius 20, padding 24 expanded and 16 compact, body
// 16/24 and metadata 13/18 from the personal type scale) and, on a wide
// window, a table row: date and time, workspace, kind, status, actions.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/my_reservations.dart';
import '../../domain/my_reservations_composition.dart';
import '../../domain/reservation.dart';
import '../../providers/reservation_providers.dart';
import '../booking_error_text.dart';
import '../seat_tap/seat_tap_features.dart' show waitingBookingIdsProvider;
import 'my_reservations_body.dart';
import 'my_reservations_layout.dart';

/// The sentence for an action a host refused: a typed refusal or a lost
/// answer in the read's own words, else the host's booking reason, else
/// the plain failure.
String _actionWords(AppLocalizations l10n, Object error) =>
    switch (error) {
      MyReservationsRefused() || TimeoutException() => problemWords(l10n, error),
      _ => bookingErrorText(
          l10n,
          error,
          knownRefusalText(l10n, error) ?? l10n.myReservationsActionFailed,
        ),
    };

enum _Act { checkIn, cancel }

class MyReservationCard extends ConsumerStatefulWidget {
  const MyReservationCard({
    super.key,
    required this.entry,
    required this.query,
    this.layout = MyReservationsLayout.compact,
  });

  final MyReservationEntry entry;

  /// The composition the row belongs to: its actions go through it.
  final MyReservationsQuery query;

  /// A card, or a row of the wide table.
  final MyReservationsLayout layout;

  @override
  ConsumerState<MyReservationCard> createState() => _MyReservationCardState();
}

class _MyReservationCardState extends ConsumerState<MyReservationCard> {
  _Act? _busy;
  _Act? _failed;
  Object? _error;

  void _set({_Act? busy, _Act? failed, Object? error}) => setState(() {
        _busy = busy;
        _failed = failed;
        _error = error;
      });

  /// Asks before the booking is cancelled, and names the [invoice] its rent stands on.
  Future<bool> _confirmCancel(String? invoice) async {
    final l10n = context.l10n;
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.myReservationsCancelTitle),
        content: invoice == null
            ? Text(l10n.myReservationsCancelBody)
            : Text(l10n.rentalCancelOnInvoice(invoice), key: const ValueKey('my-reservation-cancel-invoice')),
        actions: [
          TextButton(
            key: const ValueKey('my-reservation-cancel-keep'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.myReservationsKeep),
          ),
          FilledButton(
            key: const ValueKey('my-reservation-cancel-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.myReservationsCancel),
          ),
        ],
      ),
    );
    return agreed ?? false;
  }

  Future<void> _run(_Act act) async {
    final e = widget.entry;
    final composer = ref.read(myReservationsComposerProvider(widget.query).notifier);
    final page = AppSnack.pageOf(context);
    final l10n = context.l10n;
    _set(busy: act);
    try {
      await switch (act) {
        _Act.checkIn => composer.checkIn(e.source, e.item.id),
        _Act.cancel => composer.cancel(e.source, e.item.id),
      };
    } on Object catch (error, st) {
      TraceLogger.instance.warn(
        'reservations',
        'a host refused an action on my reservation',
        error: error,
        stackTrace: st,
      );
      if (mounted) _set(failed: act, error: error);
      return;
    }
    // The row may have left this tab: the page was taken before.
    if (page.mounted) {
      AppSnack.success(page, switch (act) {
        _Act.checkIn => l10n.myReservationsCheckInDone,
        _Act.cancel => l10n.myReservationsCancelDone,
      });
    }
    if (mounted) _set();
  }

  Future<void> _cancel() async {
    final e = widget.entry;
    final invoice = await ref.read(myReservationsComposerProvider(widget.query).notifier).invoiceOf(e.source, e.item.id);
    if (!mounted) return;
    if (await _confirmCancel(invoice) && mounted) await _run(_Act.cancel);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final e = widget.entry;
    final item = e.item;
    final now = ref.watch(clockProvider).now();
    final open = item.status == ReservationStatus.reserved && item.endsAt.isAfter(now);
    final today = e.wall(now);
    final canCheckIn = open &&
        e.day == DateTime(today.year, today.month, today.day);
    final failed = _failed;
    final error = _error;
    final busy = _busy != null;
    final banner = failed != null && error != null
        ? InlineBanner(
            key: ValueKey('my-reservation-failed-${item.id}'),
            icon: Icons.error_outline,
            text: _actionWords(l10n, error),
            actionLabel: l10n.commonRetry,
            onAction: () => _run(failed),
          )
        : null;
    final actions = Wrap(
              spacing: AppSpacing.sm,
              children: [
                TextButton(
                  key: ValueKey('my-reservation-view-${item.id}'),
                  onPressed: () => _showSheet(
                    context,
                    query: widget.query,
                    entry: e,
                  ),
                  child: Text(l10n.myReservationsView),
                ),
                if (canCheckIn)
                  TextButton(
                    key: ValueKey('my-reservation-checkin-${item.id}'),
                    onPressed: busy ? null : () => _run(_Act.checkIn),
                    child: Text(l10n.myReservationsCheckIn),
                  ),
                if (open)
                  TextButton(
                    key: ValueKey('my-reservation-cancel-${item.id}'),
                    onPressed: busy ? null : _cancel,
                    child: Text(l10n.myReservationsCancel),
                  ),
              ],
            );
    if (widget.layout == MyReservationsLayout.table) {
      return MyReservationTableRow(
        key: ValueKey('my-reservation-${item.id}'),
        entry: e,
        actions: actions,
        banner: banner,
      );
    }
    return Card(
      key: ValueKey('my-reservation-${item.id}'),
      shape: myReservationsCardShape(context),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: widget.layout.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Details(entry: e),
            if (banner != null) ...[
              const SizedBox(height: AppSpacing.sm),
              banner,
            ],
            actions,
          ],
        ),
      ),
    );
  }
}

/// What, where, when and where it stands; the times on the workspace's
/// own wall clock, its zone named when the device's differs.
class _Details extends ConsumerWidget {
  const _Details({required this.entry});

  final MyReservationEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final theme = Theme.of(context);
    final item = entry.item;
    final label = item.placeLabel.isEmpty ? l10n.myReservationsUnnamedPlace : item.placeLabel;
    final checkedIn = item.checkedInAt;
    final checkedOut = item.checkedOutAt;
    final zone = entry.foreignZone;
    String at(DateTime instant) => format.wallTime(entry.wall(instant));
    // C4 -- a compact card says when first, then what and where.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${myReservationDay(format, entry.day)} · ${at(item.startsAt)}–${at(item.endsAt)}',
          key: ValueKey('my-reservation-times-${item.id}'),
          style: theme.textTheme.bodyLarge,
        ),
        if (zone != null)
          Text(
            l10n.myReservationsTimesIn(zone),
            key: ValueKey('my-reservation-zone-${item.id}'),
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Icon(myReservationKindIcon(item.placeKind)),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(label, style: theme.textTheme.titleMedium)),
            Text(
              myReservationStatusWords(l10n, item.status,
                  waiting: ref.watch(waitingBookingIdsProvider).contains(item.id)),
              key: ValueKey('my-reservation-status-${item.id}'),
              style: theme.textTheme.labelLarge,
            ),
          ],
        ),
        Text(
          '${myReservationKindWords(l10n, item.placeKind)} · ${item.workspaceName}',
          style: theme.textTheme.bodySmall,
        ),
        if (checkedIn != null)
          Text(l10n.myReservationsCheckedInAt(at(checkedIn)), style: theme.textTheme.bodySmall),
        if (checkedOut != null)
          Text(l10n.myReservationsCheckedOutAt(at(checkedOut)), style: theme.textTheme.bodySmall),
      ],
    );
  }
}

/// View: the booking read again from its own host, in a sheet.
Future<void> _showSheet(
  BuildContext context, {
  required MyReservationsQuery query,
  required MyReservationEntry entry,
}) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ViewSheet(query: query, entry: entry),
    );

class _ViewSheet extends ConsumerStatefulWidget {
  const _ViewSheet({required this.query, required this.entry});

  final MyReservationsQuery query;
  final MyReservationEntry entry;

  @override
  ConsumerState<_ViewSheet> createState() => _ViewSheetState();
}

class _ViewSheetState extends ConsumerState<_ViewSheet> {
  late Future<MyReservationItem> _read = _load();

  Future<MyReservationItem> _load() => ref
      .read(myReservationsComposerProvider(widget.query).notifier)
      .view(widget.entry.source, widget.entry.item.id);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: Padding(
        key: const ValueKey('my-reservation-sheet'),
        padding: AppSpacing.gutterAll,
        child: FutureBuilder<MyReservationItem>(
          future: _read,
          builder: (context, snapshot) {
            final fresh = snapshot.data;
            final error = snapshot.error;
            if (fresh != null) {
              return _Details(
                entry: MyReservationEntry(
                  item: fresh,
                  source: widget.entry.source,
                  zone: widget.entry.zone,
                ),
              );
            }
            if (error != null) {
              return InlineBanner(
                key: const ValueKey('my-reservation-sheet-failed'),
                icon: Icons.error_outline,
                text: _actionWords(l10n, error),
                actionLabel: l10n.commonRetry,
                onAction: () {
                  final again = _load();
                  setState(() {
                    _read = again;
                  });
                },
              );
            }
            return const LinearProgressIndicator();
          },
        ),
      ),
    );
  }
}
