// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/providers/credit_providers.dart';
import '../../domain/booking_use.dart';
import '../../providers/booking_use_provider.dart';

/// The words for what a booking uses, one for each part: the one place that makes them, for a single booking and for the
/// months of a repeat. [name] is the person's when somebody else books for them.
List<String> _bookingUseWords(
  AppLocalizations l10n,
  BookingUse use, {
  required String Function(int cents) price,
  String? name,
}) {
  // A refused booking uses nothing: only the refusal is said.
  final lines = [
    if (use.refused && name == null)
      l10n.quotaExceededError
    else if (use.refused)
      l10n.bookingUseRefusedOfMember
    else ...[
      if (use.withinPlan case final part?) l10n.bookingUsePlan(part.used, part.included),
      if (use.granted case final part?) l10n.bookingUseGranted(part.count, part.left),
      if (use.carnet case final part?) l10n.bookingUseCarnet(part.count, part.left),
      if (use.chargedCents case final cents?) l10n.bookingUseCharged(price(cents)),
      if (use.uncovered > 0) l10n.bookingUseBeyond(use.uncovered),
    ],
  ];
  if (lines.isEmpty) lines.add(l10n.bookingUseNone);
  return name == null ? lines : [for (final line in lines) l10n.titleDashDetail(name, line)];
}

/// How an amount reads beside a booking, in the currency of the business and with the word on VAT where it charges it.
String Function(int cents) _priceOf(BuildContext context, WidgetRef ref) {
  final currency = ref.watch(spaceCurrencyProvider);
  final chargesVat = ref.watch(businessChargesVatProvider);
  return (cents) {
    final amount = appFormatOf(context).money(cents, currency: currency);
    return chargesVat ? context.l10n.rosterPriceVat(amount) : amount;
  };
}

/// What the booking under review uses, a line for each part; where that is not the whole answer, how it is settled.
class BookingUseLines extends ConsumerWidget {
  const BookingUseLines({super.key, required this.ask, this.name});

  /// The booking asked about; null where nothing can be read.
  final BookingUseAsk? ask;

  /// The person's name when somebody else books for them.
  final String? name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uses = ask == null ? null : ref.watch(bookingUseProvider(ask!));
    if (uses == null) return const BookingChargePending();
    final price = _priceOf(context, ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final use in uses)
          for (final (i, line) in _bookingUseWords(context.l10n, use, price: price, name: name).indexed)
            Text(
              line,
              key: ValueKey('booking-use-$i'),
              style: use.refused ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
            ),
        if (uses.any((use) => !use.isWholeAnswer)) const BookingChargePending(),
      ],
    );
  }
}

/// What each month of a repeat uses: a line for a month.
class BookingUseMonths extends ConsumerWidget {
  const BookingUseMonths({super.key, required this.ask, required this.monthLabels});

  final BookingUseAsk ask;

  /// How each month (yyyy-MM) reads.
  final Map<String, String> monthLabels;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uses = ref.watch(bookingUseProvider(ask));
    if (uses == null) return const BookingChargePending();
    final price = _priceOf(context, ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final use in uses)
          Text(
            context.l10n.titleDashDetail(
              monthLabels[use.period] ?? use.period,
              _bookingUseWords(context.l10n, use, price: price).join(' · '),
            ),
            key: ValueKey('booking-series-use-${use.period}'),
            style: use.refused ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
          ),
        if (uses.any((use) => !use.isWholeAnswer)) const BookingChargePending(),
      ],
    );
  }
}

/// Says how a booking is settled, where its cost cannot be said before the tap.
class BookingChargePending extends StatelessWidget {
  const BookingChargePending({super.key});

  @override
  Widget build(BuildContext context) => Text(
    context.l10n.uxBookingChargePending,
    key: const ValueKey('booking-charge-context'),
    style: Theme.of(context).textTheme.bodySmall,
  );
}
