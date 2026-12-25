// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the lines of a document need to be read on one row each: the rates they may pick decide whether there is a VAT
// column, their days whether there is one for the day.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../domain/vat_rates_in_force.dart';
import '../../providers/credit_providers.dart' show businessChargesVatProvider;
import '../../providers/money_providers.dart' show vatRatesProvider;
import 'document_composer.dart';
import 'line_table.dart';

/// The VAT rates a line of [draft] may pick: those in force, and a switched-off one a line already charges. A business that
/// charges no VAT has none to pick, since the server would drop it.
List<VatRate> documentLineRates(WidgetRef ref, CommercialDocumentDraft draft) {
  final rates = (ref.watch(vatRatesProvider).value ?? const <VatRate>[]) // empty-ok: the rates only offer a choice; none leaves the business's default
      .inForceOr(draft.lines.map((line) => line.rateId));
  return ref.watch(businessChargesVatProvider) ? rates : const [];
}

/// The width a page's form needs to keep every line of [draft] on one row, its margins with it; [ofDocument] is the day of
/// the whole document, without which the lines may show days of their own.
double documentFormMinWidth(BuildContext context, WidgetRef ref, CommercialDocumentDraft draft, {required DateTime? ofDocument}) {
  final offered = documentLineRates(ref, draft);
  // rates not read yet count as there, so that nothing moves when they come
  final taxed = ref.watch(businessChargesVatProvider) && (offered.isNotEmpty || !ref.watch(vatRatesProvider).hasValue);
  return 2 * AppSpacing.md +
      LineTable.oneRowRoom(context, numbered: draft.numberStep != null, dated: draft.showsDays(ofDocument), taxed: taxed);
}
