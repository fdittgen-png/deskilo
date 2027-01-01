// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3626 (desk M7) — New booking: a side panel (K3) opened by free time on a
// board, or by N, with the place and the times filled in as they were drawn.
// It is the booking sheet the Reserve hub uses — the same granularity, repeat,
// book-for and refusal rules — in the task surface.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/trace/trace_logger.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/dropdown_field.dart';
import '../../core/ui/kit/record_pane_bar.dart';
import '../../features/events/providers/event_providers.dart';
import '../../features/reservations/application/book_seat.dart';
import '../../features/reservations/application/booking_recovery.dart';
import '../../features/reservations/presentation/booked_for_text.dart';
import '../../features/reservations/presentation/booking_error_text.dart';
import '../../features/reservations/presentation/booking_feedback.dart';
import '../../features/reservations/presentation/widgets/booking_recovery_sheet.dart';
import '../../features/reservations/presentation/widgets/booking_sheet.dart';
import '../../features/reservations/presentation/widgets/series_preview_dialog.dart';
import '../../features/reservations/presentation/widgets/series_result_dialog.dart';
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'desk_booking_form.dart';
import 'desk_calendar.dart';
import 'desk_calendar_actions.dart';

/// The key of the New booking panel.
@visibleForTesting
const Key deskNewBookingKey = ValueKey('desk-new-booking');

/// The key of the panel's place choice.
const Key _deskNewBookingPlaceKey = ValueKey('desk-new-booking-place');

/// What a board asks New booking for: the places the panel offers, the one
/// chosen, its day (and the times drawn on it), and when the next booking of a
/// place begins so the window never runs into it.
typedef DeskNewBooking = ({
  List<DeskPlace> seats,
  DeskPlace place,
  DateTime day,
  DrawnTimes? drawn,
  DateTime? Function(DeskPlace place, DateTime from) capOf,
});

/// Opens New booking as a side panel and books what it returns; whether a
/// booking was made of it.
Future<bool> showDeskNewBooking(
  BuildContext context,
  WidgetRef ref,
  DeskNewBooking ask,
) async {
  final form = DeskBookingForm.read(ref, ask.day, ask.drawn);
  if (form == null) return false;
  // The place the panel ended on: the choice itself does not carry it.
  final chosen = ValueNotifier<DeskPlace>(ask.place);
  final choice = await showTask<BookingChoice>(
    context,
    size: TaskSize.standard,
    sessionKey: deskNewBookingKey,
    builder: (_) => _DeskNewBookingPanel(
      seats: ask.seats,
      chosen: chosen,
      sheetOf: (context, p) =>
          form.sheetOf(context, p, ask.capOf(p, form.windowOf(p).start)),
    ),
  );
  final booked = chosen.value;
  chosen.dispose();
  if (choice == null || !context.mounted) return false;
  // The choice belongs to the workspace the panel opened for.
  if (ref.read(currentWorkspaceProvider).value?.id != form.workspaceId) return false;
  return _book(
    context,
    ref,
    choice,
    workspaceId: form.workspaceId,
    myMemberId: form.myMemberId,
    seat: booked,
  );
}

/// The panel: the place choice over the booking sheet.
class _DeskNewBookingPanel extends StatefulWidget {
  const _DeskNewBookingPanel({
    required this.seats,
    required this.chosen,
    required this.sheetOf,
  });

  final List<DeskPlace> seats;
  final ValueNotifier<DeskPlace> chosen;
  final Widget Function(BuildContext context, DeskPlace place) sheetOf;

  @override
  State<_DeskNewBookingPanel> createState() => _DeskNewBookingPanelState();
}

class _DeskNewBookingPanelState extends State<_DeskNewBookingPanel> {
  DeskPlace get _place => widget.chosen.value;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      key: deskNewBookingKey,
      appBar: recordPaneBar(
        context,
        title: l10n.calendarDeskNew,
        onClose: () => Navigator.of(context).maybePop(),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDropdownField<String>(
              key: _deskNewBookingPlaceKey,
              value: _place.id,
              label: l10n.calendarDeskColumnPlace,
              items: [for (final s in widget.seats) (s.id, s.name)],
              onChanged: (id) => setState(
                () => widget.chosen.value = widget.seats.firstWhere(
                  (s) => s.id == id,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            widget.sheetOf(context, _place),
          ],
        ),
      ),
    );
  }
}

/// What the panel's choice asked for, and what the server answered; whether
/// there is a booking now.
Future<bool> _book(
  BuildContext context,
  WidgetRef ref,
  BookingChoice choice, {
  required String workspaceId,
  required String? myMemberId,
  required DeskPlace seat,
}) async {
  final l10n = context.l10n;
  if (choice.block) return false;
  final ask = ownSeriesAsk(choice, workspaceId, seat.id, myMemberId);
  if (!await confirmSeriesPreview(
        context,
        () => ref.read(seriesPreviewerProvider),
        ask,
      ) ||
      !context.mounted) {
    return false;
  }
  try {
    final outcome = await bookFromDesk(
      ref,
      (
        workspaceId: workspaceId,
        seatId: seat.id,
        start: choice.start,
        end: choice.end,
        checkIn: choice.walkUp || choice.checkInNow,
        forMemberId: choice.forMemberId,
        pattern: choice.pattern,
        until: choice.until,
      ),
      myMemberId: myMemberId,
    );
    if (!context.mounted) return true;
    switch (outcome) {
      case SentForConfirmation(:final subjectMemberId):
        AppSnack.success(
          context,
          bookedForText(l10n, ref, subjectMemberId),
          replace: true,
        );
      case Booked(:final checkedIn, :final start, :final end):
        announceBooking(
          context,
          l10n,
          checkedIn: checkedIn,
          start: start,
          end: end,
          spaceName: seat.name,
          now: ref.read(clockProvider).now(),
        );
      case SeriesBooked(:final result):
        await showSeriesResultDialog(context, result);
    }
  } on BookingIntentNotSaved catch (e, st) {
    TraceLogger.instance.warn('calendar', 'desk booking intent not saved',
        error: e, stackTrace: st);
    if (context.mounted) {
      AppSnack.error(context, bookingRecoveryNotSavedText(l10n), replace: true);
    }
    return false;
  } on BookingOutcomeUnknown catch (e, st) {
    TraceLogger.instance.warn('calendar', 'desk booking answer lost; intent kept',
        error: e, stackTrace: st);
    if (context.mounted) {
      await showBookingRecoverySheet(context, ref, e.intent, spaceName: seat.name);
      if (context.mounted) invalidateBookingData(ref);
    }
    return false;
  } on Object catch (e, st) {
    TraceLogger.instance.error('calendar', 'desk booking failed',
        error: e, stackTrace: st);
    if (context.mounted) {
      AppSnack.error(
        context,
        bookingErrorText(l10n, e, l10n.reserveBookingFailed),
        replace: true,
        wayOut: bookingWayOut(l10n, e),
      );
      // refused: somebody may have been faster, so what the page shows is read again
      invalidateBookingData(ref);
    }
    return false;
  }
  if (context.mounted) invalidateBookingData(ref);
  return true;
}
