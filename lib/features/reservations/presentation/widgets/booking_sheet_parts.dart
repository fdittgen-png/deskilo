// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_date_picker.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/open_modal.dart';

/// #5232 — the gap between an expanded section's header and its first
/// field, so a floating label is not pressed against the header.
const bookingSectionPadding = EdgeInsets.only(top: AppSpacing.sm);

/// #2016 — Reserve (the default) or Check in now in the booking sheet: an
/// explicit choice, never inferred from how the sheet was opened.
class BookingModeSelector extends StatelessWidget {
  const BookingModeSelector({
    super.key,
    required this.walkUp,
    required this.onChanged,
  });

  final bool walkUp;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SegmentedButton<bool>(
      key: const ValueKey('booking-mode'),
      showSelectedIcon: false,
      segments: [
        ButtonSegment(
          value: false,
          label: Text(
            key: const ValueKey('booking-mode-reserve'),
            // #4849 -- never "Reserve": that is the sheet's action button.
            l10n.bookingModeReserveAhead,
          ),
        ),
        ButtonSegment(
          value: true,
          label: Text(
            key: const ValueKey('booking-mode-check-in'),
            l10n.bookingModeCheckInNow,
          ),
        ),
      ],
      selected: {walkUp},
      onSelectionChanged: (v) => onChanged(v.single),
    );
  }
}

/// #2016 — the reservation overlaps another booking on the seat.
class BookingOverlapNotice extends StatelessWidget {
  const BookingOverlapNotice({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Text(
      key: const ValueKey('booking-overlap'),
      context.l10n.bookingOverlapsAnother,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.error,
      ),
    ),
  );
}

/// A From / Until row of the booking sheet: the time on the workspace
/// clock, edited through the platform time picker.
class BookingTimeTile extends StatelessWidget {
  const BookingTimeTile({
    super.key,
    required this.label,
    required this.value,
    required this.onPicked,
  });

  final String label;
  final DateTime value;
  final void Function(TimeOfDay) onPicked;

  @override
  Widget build(BuildContext context) {
    final timeFormat = appFormatOf(context); // #1150
    return ListTile(
      key: const ValueKey('booking-sheet-parts-list-tile'),
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      trailing: Text(timeFormat.time(value)),
      onTap: () async {
        final picked = await showAppTimePicker(
          context: context,
          initialTime: TimeOfDay.fromDateTime(appFormatOf(context).wall(value)),
        );
        if (picked != null) onPicked(picked);
      },
    );
  }
}

/// The "Repeat until" row of the booking sheet: up to 180 days ahead of
/// [first].
class BookingDateTile extends StatelessWidget {
  const BookingDateTile({
    super.key,
    required this.label,
    required this.value,
    required this.first,
    required this.lastDays,
    required this.onPicked,
  });

  final String label;
  final DateTime value;
  final DateTime first;

  /// How many days after [first] the picker reaches: the last day the server accepts.
  final int lastDays;
  final void Function(DateTime) onPicked;

  @override
  Widget build(BuildContext context) => ListTile(
    key: const ValueKey('booking-sheet-parts-list-tile-2'),
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    trailing: Text(appFormatOf(context).dates(DateShape.date).format(WorkspaceTime.wall(value))),
    onTap: () async {
      final picked = await showAppDatePicker(
        context: context,
        initialDate: WorkspaceTime.wall(value),
        // display(): appFormatOf(context).wall(TZDateTime) lands in package:timezone's
        // default-UTC tz.local (#417) — a Paris midnight became Sunday.
        firstDate: appFormatOf(context).wall(first),
        lastDate: appFormatOf(context).wall(first).add(Duration(days: lastDays)),
      );
      if (picked != null) onPicked(picked);
    },
  );
}

/// The end of the booking sheet's header: the help dot (when the sheet has a
/// provider scope) and the way out. The sheet fills the screen, so it carries
/// its own close; closing chooses nothing and books nothing.
class BookingSheetActions extends StatelessWidget {
  const BookingSheetActions({required this.helpDot, super.key});

  /// Whether the help dot is shown: pure-widget tests pump the sheet without a
  /// ProviderScope, and the dot needs one.
  final bool helpDot;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (helpDot)
        HelpDot(
          context.l10n.helpHintReserveTip4Topic,
          anchor: HelpAnchor.reservationsBookingSheet,
        ),
      const SheetCloseButton(key: ValueKey('booking-sheet-close')),
    ],
  );
}

/// Whether a Riverpod scope is above [context]: the scope's inherited widget is private, so probing means asking for the
/// container and treating the StateError as "none".
bool hasProviderScope(BuildContext context) {
  try {
    ProviderScope.containerOf(context, listen: false);
    return true;
  } on StateError catch (e, st) {
    TraceLogger.instance.log(TraceLevel.info, 'reservations', 'booking_sheet: StateError handled', error: e, stackTrace: st);
    return false;
  }
}
