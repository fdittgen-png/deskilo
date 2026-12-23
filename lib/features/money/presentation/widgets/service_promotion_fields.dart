// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4681 -- an item's promotion, in the service sheet while the promotions are on: a promotional price below the regular
// one, and the first and last day it runs on the business's own calendar; an empty price is no promotion. The sheet
// checks it with the server's rules before it sends it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/item_promotion.dart';
import '../../providers/credit_providers.dart' show spaceChargesVatProvider, spaceCurrencyProvider;
import '../vat_price_label.dart';

/// What the promotion fields hold while the sheet is open; the sheet reads [promotion] when it saves.
class ServicePromotionDraft extends ChangeNotifier {
  ServicePromotionDraft(ItemPromotion held, {required String priceText})
    : price = TextEditingController(text: priceText),
      _from = held.from,
      _until = held.until;

  final TextEditingController price;
  DateTime? _from;
  DateTime? _until;

  DateTime? get from => _from;
  set from(DateTime? value) {
    _from = value;
    notifyListeners();
  }

  DateTime? get until => _until;
  set until(DateTime? value) {
    _until = value;
    notifyListeners();
  }

  /// The promotion the fields say, read with [format]; null when a price was typed that is not one.
  ItemPromotion? promotion(AppFormat format) {
    final text = price.text.trim();
    if (text.isEmpty) return ItemPromotion.none;
    final cents = format.parseMinor(text);
    if (cents == null) return null;
    return ItemPromotion(priceCents: cents, from: _from, until: _until);
  }

  @override
  void dispose() {
    price.dispose();
    super.dispose();
  }
}

/// The promotion fields of the service sheet.
class ServicePromotionFields extends ConsumerWidget {
  const ServicePromotionFields({super.key, required this.draft, this.priceProblem = false, this.datesProblem = false});

  final ServicePromotionDraft draft;
  final bool priceProblem;
  final bool datesProblem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) => FormSection(
        title: l10n.servicePromoSection,
        children: [
          AppAmountField(
            key: const ValueKey('services-promo-price'),
            controller: draft.price,
            label: l10n.servicePromoPrice,
            currency: ref.watch(spaceCurrencyProvider) ?? '',
            allowNegative: false,
            error: priceProblem ? l10n.servicePromoPriceBelow : null,
            helper: priceVatHint(l10n, chargesVat: ref.watch(spaceChargesVatProvider)),
          ),
          const FormGap(),
          AppDateField(
            key: const ValueKey('services-promo-from'),
            label: l10n.bookPeriodsFrom,
            value: draft.from,
            onChanged: (d) => draft.from = d.date,
          ),
          const FormGap(),
          AppDateField(
            key: const ValueKey('services-promo-until'),
            label: l10n.bookPeriodsTo,
            value: draft.until,
            error: datesProblem ? l10n.servicePromoUntilBeforeFrom : null,
            onChanged: (d) => draft.until = d.date,
          ),
        ],
      ),
    );
  }
}
