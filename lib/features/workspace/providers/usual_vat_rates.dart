// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The usual VAT rates of a country, asked for where a business is created. The money feature owns the catalogue and the app
// fills this from it (lib/app/country_coverage_wiring.dart), so this feature imports none of it.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Answers the usual VAT rates of a country by its code; none until the app fills it, and none for a country without VAT.
final usualVatRatesProvider = Provider<List<VatRate> Function(WidgetRef ref, String country)>((ref) => (_, _) => const []);
