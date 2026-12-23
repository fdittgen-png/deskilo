// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The repeat of the rent-out form: how often a place is rented again and the last day of it; and what that comes to, said
// before the tap: the dates that are taken, and the price of the free ones together.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/domain/rental_series.dart';
import '../../../money/providers/space_rental_providers.dart';

/// The repeat being chosen: how often, null for once, and its last day, null while the field holds none.
class RentOutRepeat {
  RentalRepeat? every;
  DateTime? until;
}

/// The key the problem of the last day is shown under.
const rentOutUntilDayKey = 'repeat-until';

/// The words of [problem] of a repeat.
String rentalSeriesProblemText(AppLocalizations l10n, RentalSeriesProblem problem) => switch (problem) {
  RentalSeriesProblem.untilBeforeStart => l10n.spaceRentalRepeatBeforeStart,
  RentalSeriesProblem.tooMany => l10n.spaceRentalRepeatTooMany('$maxRentalSeriesDates'),
  RentalSeriesProblem.overlap => l10n.spaceRentalRepeatOverlap,
  RentalSeriesProblem.noTime => l10n.spaceRentalEndNotAfterStart,
};

/// [days] one after the other, each with its year.
String rentalDaysText(AppFormat format, Iterable<DateTime> days) =>
    days.map(format.dates(DateShape.date).format).join(', ');

/// How often the rental of [repeat] is booked again, and until which day.
class RentOutRepeatFields extends StatelessWidget {
  const RentOutRepeatFields({required this.repeat, required this.first, required this.onChanged, super.key});

  final RentOutRepeat repeat;

  /// The first day rented, which the last is not before; null while none is chosen.
  final DateTime? first;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final every = AppDropdownField<RentalRepeat?>(
      key: const ValueKey('space-rent-out-repeat'),
      label: l10n.spaceRentalRepeats,
      value: repeat.every,
      items: [
        (null, l10n.repeatNone),
        (RentalRepeat.weekly, l10n.repeatWeekly),
        (RentalRepeat.monthly, l10n.spaceRentalRepeatMonthly),
      ],
      onChanged: (chosen) {
        repeat.every = chosen;
        onChanged();
      },
    );
    if (repeat.every == null) return every;
    return FieldPair(
      first: every,
      second: AppDateField(
        key: const ValueKey('space-rent-out-repeat-until'),
        fieldKey: rentOutUntilDayKey,
        label: l10n.spaceRentalRepeatUntil,
        value: repeat.until,
        first: first,
        isRequired: true,
        onChanged: (read) {
          repeat.until = read.date;
          onChanged();
        },
      ),
    );
  }
}

/// What the repeat [ask] comes to: "3 of 24 dates are taken: …", then the total of the free dates with their count, VAT
/// inside. A failed read is said as one, with Try again.
class RentalSeriesPriceLine extends ConsumerWidget {
  const RentalSeriesPriceLine({required this.ask, required this.currency, super.key});

  final RentalSeriesAsk ask;
  final String currency;

  /// "21 dates = €1,260.00 incl. VAT 20% (net €1,050.00)"; both rates where the rate changes between two dates.
  String _total(AppLocalizations l10n, AppFormat format, RentalSeriesDates dates) {
    final money = format.moneyIn(currency);
    final (line, amount) = (l10n.spaceRentalDates(dates.free), money.formatMinor(dates.amountMinor));
    final rates = dates.vatPercents.where((rate) => rate > 0);
    return rates.isEmpty
        ? l10n.spaceRentalAmount(line, amount)
        : l10n.spaceRentalAmountVat(
            line,
            amount,
            rates.map(format.ratePercent).join(' / '),
            money.formatMinor(dates.netMinor),
          );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return AsyncReadBody<RentalSeriesDates>.part(
      value: ref.watch(rentalSeriesDatesProvider(ask)),
      onRetry: () => ref.invalidate(rentalSeriesDatesProvider(ask)),
      retryKey: const ValueKey('space-rent-out-dates-retry'),
      data: (dates) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (dates.free == 0)
            Text(l10n.spaceRentalAllTaken, key: const ValueKey('space-rent-out-all-taken'))
          else if (dates.taken.isNotEmpty)
            Text(
              l10n.spaceRentalDatesTaken(dates.taken.length, '${dates.dates.length}', rentalDaysText(format, dates.taken)),
              key: const ValueKey('space-rent-out-taken'),
            ),
          if (dates.unpriced.isNotEmpty)
            Text(
              l10n.spaceRentalDatesNoPrice(rentalDaysText(format, dates.unpriced)),
              key: const ValueKey('space-rent-out-dates-no-price'),
            )
          else if (dates.free > 0)
            Text(
              _total(l10n, format, dates),
              key: const ValueKey('space-rent-out-quote'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
        ],
      ),
    );
  }
}
