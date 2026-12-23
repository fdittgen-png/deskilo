// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/place_feedback.dart';
import '../../providers/booking_use_provider.dart';
import 'booking_use_lines.dart';
import 'booking_window_summary.dart';
import 'place_feedback_bar.dart';

/// Keeps confirmation reachable while the draft and secondary details scroll.
class BookingSheetFrame extends StatelessWidget {
  const BookingSheetFrame({
    super.key,
    required this.children,
    required this.action,
  });
  final List<Widget> children;
  final Widget action;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.sm,
            AppSpacing.xl,
            MediaQuery.viewInsetsOf(context).bottom + AppSpacing.sm,
          ),
          child: SizedBox(width: double.infinity, child: action),
        ),
      ],
    ),
  );
}

/// Reviews the current draft immediately before its primary action.
class BookingReviewSummary extends StatelessWidget {
  const BookingReviewSummary({
    super.key,
    required this.resource,
    required this.person,
    required this.window,
    required this.today,
    this.timezone,
    this.recurrence,
    this.walkUp = false,
    this.resourcePriceLabel,
    this.use,
    this.saidBelow = false,
  });
  final List<String> resource;
  final String person;
  final ({DateTime start, DateTime end}) window;
  final DateTime today;
  final String? timezone;
  final String? recurrence;
  final bool walkUp;
  final String? resourcePriceLabel;

  /// The booking to say the use of, with the person's name when somebody else books for them; null where none can be read.
  final ({BookingUseAsk ask, String? name})? use;

  /// Whether a repeat is chosen, whose months say below what they use.
  final bool saidBelow;

  @override
  Widget build(BuildContext context) {
    final words = context.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              resource.where((s) => s.isNotEmpty).join(' · '),
              key: const ValueKey('booking-review-resource'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(words.labelWithValue(words.uxBookingFor, person)),
            if (walkUp) Text(words.planStartNow),
            BookingWindowSummary(
              window: window,
              today: today,
              timezone: timezone,
            ),
            if (recurrence case final repeat?) Text(words.labelWithValue(words.planRepeatLabel, repeat)),
            if (resourcePriceLabel case final price?)
              Text(price, key: const ValueKey('booking-known-price')),
            if (use case final asked?)
              BookingUseLines(ask: asked.ask, name: asked.name)
            else if (!saidBelow)
              const BookingChargePending(),
          ],
        ),
      ),
    );
  }
}

/// Maintenance is a separate management decision, outside booking options.
class BookingManagementOptions extends StatelessWidget {
  const BookingManagementOptions({super.key, required this.onBlock});
  final VoidCallback onBlock;

  @override
  Widget build(BuildContext context) {
    final words = context.l10n;
    return ExpansionTile(
      key: const ValueKey('booking-manage-options'),
      tilePadding: EdgeInsets.zero,
      title: Text(words.uxManageResource),
      children: [
        TextButton.icon(
          key: const ValueKey('booking-review-summary-plan-make-not-reservable'),
          icon: const Icon(Icons.block),
          label: Text(words.planMakeNotReservable),
          onPressed: onBlock,
        ),
      ],
    );
  }
}

/// #3066 — the rating of the place is one tap away, not above the button.
class BookingRateOption extends StatelessWidget {
  const BookingRateOption({super.key, required this.seatId});
  final String seatId;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: const ValueKey('booking-rate-place'),
    tilePadding: EdgeInsets.zero,
    childrenPadding: EdgeInsets.zero,
    title: Text(context.l10n.bookingRatePlace),
    children: [PlaceFeedbackBar(kind: PlaceKind.seat, id: seatId)],
  );
}
