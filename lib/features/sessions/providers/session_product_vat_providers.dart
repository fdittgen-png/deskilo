// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT inside the price of a pass or a membership, as its sale will invoice it: the rate of the service it is sold
// as, else the business's default rate. A product's price always holds the VAT.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate, VatRegime, vatRegimeFromWire;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/settled_value.dart';
import '../../money/domain/service_item.dart';
import '../../money/domain/till_offline.dart' show taxInGross;
import '../../money/providers/money_providers.dart' show allServicesProvider, vatRatesProvider;
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;

/// What VAT the open business's products hold.
@immutable
class SessionProductVat {
  const SessionProductVat({required this.charged, this.rates = const [], this.rateOfService = const {}});

  /// Whether the business charges VAT; without it nothing is said about VAT.
  final bool charged;
  final List<VatRate> rates;

  /// The rate each service names, by service id; a service that names none takes the default rate.
  final Map<String, String> rateOfService;

  /// The percent inside the price of a product sold as the service [itemId]; null while it is not known, or without VAT.
  num? percentOf(String? itemId) {
    if (!charged) return null;
    final named = rateOfService[itemId] ?? '';
    return (named.isEmpty
            ? rates.where((r) => r.isDefault && r.active)
            : rates.where((r) => r.id == named))
        .firstOrNull
        ?.percent;
  }

  /// [grossMinor] without the [percent] of VAT inside it, rounded as an invoice rounds it.
  static int netOf(int grossMinor, num percent) => grossMinor - taxInGross(grossMinor, (percent * 100).round());
}

/// The VAT of the products of the business open now; no VAT is said while the business is not read.
final sessionProductVatProvider = Provider.autoDispose<SessionProductVat>((ref) {
  final regime = ref.watch(currentWorkspaceProvider).settled?.vatRegime;
  if (vatRegimeFromWire(regime) != VatRegime.vatRegistered) return const SessionProductVat(charged: false);
  return SessionProductVat(
    charged: true,
    rates: ref.watch(vatRatesProvider).settled ?? const [], // empty-ok: the label then names no rate
    rateOfService: {
      for (final ServiceItem s in ref.watch(allServicesProvider).settled ?? const []) // empty-ok: the default rate
        if (s.vatRateId.isNotEmpty) s.id: s.vatRateId,
    },
  );
});
