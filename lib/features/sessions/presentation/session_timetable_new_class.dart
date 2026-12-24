// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The class a new weekly time may make itself: its name and its price in the timetable's sheet
// (session_timetable_fields.dart). Its duration and its places are those of the sheet. Everything else it is saved with is
// what the service sheet gives a new service.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/service_item.dart';
import '../../money/presentation/vat_price_label.dart';
import '../../money/presentation/widgets/vat_rate_field.dart' show newServiceSupplyClassIn;
import '../../money/providers/credit_providers.dart' show spaceChargesVatProvider, spaceCurrencyProvider;
import '../../money/providers/money_providers.dart' show vatRatesProvider;
import '../domain/first_class.dart';

/// The class to be made as the sheet holds it: whether it is chosen, and what its two texts say.
class NewClassDraft {
  NewClassDraft({required this.parsePrice, required this.supplyClass});

  /// For a sheet opened from [context]: amounts read as its reader writes them, the place of supply of a new service here.
  factory NewClassDraft.on(BuildContext context, WidgetRef ref) =>
      NewClassDraft(parsePrice: appFormatOf(context).parseMinor, supplyClass: newServiceSupplyClassIn(ref).wire);

  static const nameKey = 'className', priceKey = 'classPrice';

  /// The amount a text says in minor units, null when it says none.
  final int? Function(String text) parsePrice;
  final String supplyClass;

  /// The class with the duration and the places the sheet says; null while its price is no amount.
  NewClass? build(FormControllers fields) {
    final price = parsePrice(fields.text(priceKey));
    if (price == null) return null;
    return NewClass(
      name: fields.text(nameKey).trim(),
      priceMinor: price,
      places: int.tryParse(fields.text('entryCapacity')) ?? 0,
      fields: {
        ...ServiceDetails(durationMinutes: int.tryParse(fields.text('entryDuration'))).toCreateRow(),
        'supply_class': supplyClass,
        // none named: the business's own rate, as in the service sheet
        'vat_rate_id': null,
      },
    );
  }

  /// What the form names before saving, by field.
  FieldErrors problems(FormControllers fields, AppLocalizations l10n) {
    final price = parsePrice(fields.text(priceKey));
    return {
      if (fields.text(nameKey).trim().isEmpty) nameKey: l10n.fieldProblemRequired,
      if (price == null || price < 0) priceKey: l10n.fieldProblemNotANumber,
    };
  }
}

/// The name and the price of the class to be made; under the price stands what the customer pays, with the tax in it.
class NewClassFields extends ConsumerWidget {
  const NewClassFields({super.key, required this.draft, required this.fields});

  final NewClassDraft draft;
  final FormControllers fields;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final currency = ref.watch(spaceCurrencyProvider) ?? '';
    final chargesVat = ref.watch(spaceChargesVatProvider);
    final rates = ref.watch(vatRatesProvider).value;
    return FieldPair(
      labels: (l10n.sessionClassName, l10n.servicesPrice),
      first: AppTextField(
        key: const ValueKey('session-timetable-class-name'),
        controller: fields[NewClassDraft.nameKey],
        fieldKey: NewClassDraft.nameKey,
        label: l10n.sessionClassName,
        maxLength: ServiceLimits.nameMaxLength,
      ),
      second: ValueListenableBuilder(
        valueListenable: fields[NewClassDraft.priceKey],
        builder: (context, text, _) {
          final price = draft.parsePrice(text.text);
          return AppAmountField(
            key: const ValueKey('session-timetable-class-price'),
            controller: fields[NewClassDraft.priceKey],
            fieldKey: NewClassDraft.priceKey,
            label: l10n.servicesPrice,
            currency: currency,
            allowNegative: false,
            isRequired: true,
            helper: price == null || currency.isEmpty || rates == null
                ? priceVatHint(l10n, chargesVat: chargesVat)
                : grossPriceText(
                    l10n,
                    format.money(price, currency: currency),
                    chargesVat: chargesVat,
                    rates: rates,
                    vatRateId: '',
                    format: format,
                  ),
          );
        },
      ),
    );
  }
}
