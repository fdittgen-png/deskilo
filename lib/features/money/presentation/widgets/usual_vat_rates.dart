// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/time/clock.dart';
import '../../domain/vat_catalogue.dart';
import '../invoice_actions.dart' show workspaceTaxReference;

/// The rates usual in [country] today, the standard one as default: what a business without rates starts from.
List<VatRate> usualVatRatesOf(WidgetRef ref, String country) =>
    vatCatalogueFor(country, on: ref.read(clockProvider).now(), reference: workspaceTaxReference(ref));
